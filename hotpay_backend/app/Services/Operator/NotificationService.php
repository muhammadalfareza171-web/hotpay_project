<?php

namespace App\Services\Operator;

use App\Models\MachineSlot;
use App\Models\Notification;
use App\Models\User;
use App\Services\Whatsapp\OperatorWhatsappNotifier;
use Illuminate\Support\Facades\Schema;

/**
 * Layanan notifikasi operasional (KF10):
 * Menyimpan notifikasi stok menipis / habis untuk operator ke tabel `notifications`,
 * termasuk saat operator belum login (notifikasi tertunda berstatus `is_read = false`).
 *
 * Aturan:
 *  - stok <= ambang  -> low_stock, stok 0 -> out_of_stock (satu notifikasi belum-dibaca per slot & jenis);
 *  - stok naik / slot dikosongkan / dinonaktifkan -> notifikasi belum-dibaca untuk slot itu ditutup otomatis,
 *    supaya operator tidak melihat peringatan yang sudah tidak berlaku;
 *  - operator yang baru dibuat / baru pertama login mendapat notifikasi untuk slot yang SAAT INI bermasalah
 *    (reconcileFor), sehingga tidak ada peringatan yang terlewat.
 */
class NotificationService
{
    public const TYPES = ['low_stock', 'out_of_stock'];

    /** @return array{type: string, title: string, message: string}|null null = stok aman / slot tidak relevan */
    public function contentFor(MachineSlot $slot): ?array
    {
        $slot->loadMissing(['product', 'machine']);

        if (! $slot->is_active || ! $slot->product_id || ! $slot->product) {
            return null;
        }

        $qty = (int) $slot->stock_qty;
        $threshold = (int) $slot->low_stock_threshold;
        $machineName = $slot->machine?->machine_name ?? $slot->machine?->machine_code ?? 'Kios';

        if ($qty === 0) {
            return [
                'type' => 'out_of_stock',
                'title' => "Stok habis: {$slot->product->product_name}",
                'message' => "Slot {$slot->slot_code} ({$machineName}) kehabisan stok (0/{$slot->max_capacity} porsi). Segera lakukan restok.",
            ];
        }

        if ($qty <= $threshold) {
            return [
                'type' => 'low_stock',
                'title' => "Stok menipis: {$slot->product->product_name}",
                'message' => "Slot {$slot->slot_code} ({$machineName}) tersisa {$qty} dari {$slot->max_capacity} porsi (ambang batas {$threshold}).",
            ];
        }

        return null;
    }

    public function syncSlotStockNotification(MachineSlot $slot): void
    {
        $content = $this->contentFor($slot);

        if ($content === null) {
            // Stok sudah aman / slot kosong / nonaktif: tutup peringatan lama.
            $this->resolveFor($slot, self::TYPES);

            return;
        }

        // Jenis lain untuk slot ini tidak berlaku lagi (mis. dari "menipis" menjadi "habis").
        $this->resolveFor($slot, array_values(array_diff(self::TYPES, [$content['type']])));

        $useEpisodes = $this->supportsResolved();
        $newlyNotified = collect();

        foreach (User::operators()->where('is_active', true)->get() as $operator) {
            $activeEpisode = Notification::where('user_id', $operator->user_id)
                ->where('slot_id', $slot->slot_id)
                ->where('type', $content['type'])
                ->when($useEpisodes, fn ($q) => $q->whereNull('resolved_at'), fn ($q) => $q->where('is_read', false))
                ->orderByDesc('notification_id')
                ->first();

            if ($activeEpisode) {
                // Masih dalam episode yang sama: perbarui teks bila belum dibaca, jangan buat dobel.
                if (! $activeEpisode->is_read) {
                    $activeEpisode->update(['title' => $content['title'], 'message' => $content['message']]);
                }

                continue;
            }

            Notification::create([
                'user_id' => $operator->user_id,
                'machine_id' => $slot->machine_id,
                'slot_id' => $slot->slot_id,
                'type' => $content['type'],
                'title' => $content['title'],
                'message' => $content['message'],
                'is_read' => false,
                'created_at' => now(),
            ]);
            $newlyNotified->push($operator);
        }

        if ($newlyNotified->isNotEmpty()) {
            app(OperatorWhatsappNotifier::class)->alertStock($newlyNotified, $slot, $content);
        }
    }

    /** Tutup episode notifikasi stok untuk slot & jenis tertentu (tandai dibaca + resolved_at). */
    public function resolveFor(MachineSlot $slot, array $types): void
    {
        if ($types === []) {
            return;
        }

        $now = now();
        $useEpisodes = $this->supportsResolved();

        Notification::where('slot_id', $slot->slot_id)
            ->whereIn('type', $types)
            ->where('is_read', false)
            ->update(['is_read' => true, 'read_at' => $now] + ($useEpisodes ? ['resolved_at' => $now] : []));

        if ($useEpisodes) {
            Notification::where('slot_id', $slot->slot_id)
                ->whereIn('type', $types)
                ->whereNull('resolved_at')
                ->update(['resolved_at' => $now]);
        }
    }

    /** Kolom `resolved_at` tersedia (migration sudah dijalankan). */
    public function supportsResolved(): bool
    {
        static $supported = null;

        return $supported ??= Schema::hasColumn('notifications', 'resolved_at');
    }

    /**
     * Pastikan operator punya notifikasi untuk semua slot yang saat ini menipis / habis.
     * Hanya membuat bila operator BELUM PERNAH punya notifikasi sejenis untuk slot itu
     * (yang sudah dibaca tidak dimunculkan lagi). Dipanggil saat login dan saat membuka daftar.
     *
     * @return int jumlah notifikasi yang dibuat
     */
    public function reconcileFor(User $operator): int
    {
        $created = 0;

        $slots = MachineSlot::with(['product', 'machine'])
            ->where('is_active', true)
            ->whereNotNull('product_id')
            ->whereColumn('stock_qty', '<=', 'low_stock_threshold')
            ->get();

        foreach ($slots as $slot) {
            $content = $this->contentFor($slot);
            if ($content === null) {
                continue;
            }

            $already = Notification::where('user_id', $operator->user_id)
                ->where('slot_id', $slot->slot_id)
                ->where('type', $content['type'])
                ->when($this->supportsResolved(), fn ($q) => $q->whereNull('resolved_at'))
                ->exists();

            if ($already) {
                continue;
            }

            Notification::create([
                'user_id' => $operator->user_id,
                'machine_id' => $slot->machine_id,
                'slot_id' => $slot->slot_id,
                'type' => $content['type'],
                'title' => $content['title'],
                'message' => $content['message'],
                'is_read' => false,
                'created_at' => now(),
            ]);
            $created++;
        }

        return $created;
    }

    /** Belum dibaca DAN tidak sedang ditunda (dipakai untuk badge lonceng). */
    public function unreadCountFor(User $operator): int
    {
        return $this->activeUnreadQuery($operator)->count();
    }

    /** @return \Illuminate\Database\Eloquent\Builder<Notification> */
    public function activeUnreadQuery(User $operator)
    {
        $query = Notification::where(fn ($q) => $q->where('user_id', $operator->user_id)->orWhereNull('user_id'))
            ->where('is_read', false);

        // Aman bila migration snoozed_until belum dijalankan: login & dashboard tetap berfungsi.
        if ($this->supportsSnooze()) {
            $query->where(fn ($q) => $q->whereNull('snoozed_until')->orWhere('snoozed_until', '<=', now()));
        }

        return $query;
    }

    /** Kolom `snoozed_until` tersedia (migration sudah dijalankan). */
    public function supportsSnooze(): bool
    {
        static $supported = null;

        return $supported ??= \Illuminate\Support\Facades\Schema::hasColumn('notifications', 'snoozed_until');
    }

    /** Tunda semua peringatan yang belum dibaca. @return int jumlah notifikasi yang ditunda */
    public function snooze(User $operator, int $minutes): int
    {
        if (! $this->supportsSnooze()) {
            return 0;
        }

        $max = (int) config('operator.snooze_max_minutes', 240);
        $minutes = max(1, min($minutes, $max));

        return $this->activeUnreadQuery($operator)->update(['snoozed_until' => now()->addMinutes($minutes)]);
    }

    /**
     * Ringkasan "Stok Kritis!" untuk pop-up operator. Daftar slot DIHITUNG LANGSUNG dari stok saat ini
     * (aktif, berisi menu, stok <= ambang), sama seperti banner dashboard, sehingga pop-up selalu cocok
     * dengan kondisi mesin walau notifikasinya sudah dibaca. Penundaan hanya memengaruhi pop-up otomatis
     * & badge lonceng (`is_snoozed`). Yang paling kritis (habis) di atas.
     *
     * @return array{count: int, is_snoozed: bool, machine: ?array, detected_at: ?string, detected_at_label: ?string, slots: array<int, array>}
     */
    public function criticalFor(User $operator): array
    {
        $this->reconcileFor($operator);

        $rows = MachineSlot::with(['product', 'machine'])
            ->where('is_active', true)
            ->whereNotNull('product_id')
            ->whereColumn('stock_qty', '<=', 'low_stock_threshold')
            ->get()
            ->filter(fn (MachineSlot $s) => $s->product !== null);

        $notifications = Notification::where(fn ($q) => $q->where('user_id', $operator->user_id)->orWhereNull('user_id'))
            ->whereIn('slot_id', $rows->pluck('slot_id'))
            ->orderByDesc('created_at')
            ->get()
            ->groupBy('slot_id');

        $slots = $rows->map(function (MachineSlot $slot) use ($notifications) {
            $qty = (int) $slot->stock_qty;
            $capacity = max(1, (int) $slot->max_capacity);
            $n = $notifications->get($slot->slot_id)?->first();

            return [
                'notification_id' => $n?->notification_id,
                'slot_id' => $slot->slot_id,
                'slot_code' => $slot->slot_code,
                'product_id' => $slot->product_id,
                'product_name' => $slot->product->product_name,
                'image_url' => \App\Http\Resources\PublicUrl::make($slot->product->image_url),
                'stock_qty' => $qty,
                'capacity' => (int) $slot->max_capacity,
                'low_stock_threshold' => (int) $slot->low_stock_threshold,
                'percent' => (int) round($qty / $capacity * 100),
                'temperature' => $slot->temperature !== null ? (int) $slot->temperature : null,
                'is_out_of_stock' => $qty === 0,
                'created_at' => ($n?->created_at ?? $slot->updated_at)?->toIso8601String(),
            ];
        })->values()->all();

        usort($slots, fn ($a, $b) => [$a['stock_qty'], $a['slot_code']] <=> [$b['stock_qty'], $b['slot_code']]);

        $times = array_filter(array_column($slots, 'created_at'));
        $latestIso = $times ? max($times) : null;
        $detectedAt = $latestIso ? \Carbon\Carbon::parse($latestIso)->timezone('Asia/Jakarta') : null;
        $machine = $rows->first()?->machine;

        $isSnoozed = $this->supportsSnooze()
            && Notification::where(fn ($q) => $q->where('user_id', $operator->user_id)->orWhereNull('user_id'))
                ->where('is_read', false)
                ->where('snoozed_until', '>', now())
                ->exists();

        return [
            'count' => count($slots),
            'is_snoozed' => $isSnoozed,
            'machine' => $machine ? [
                'code' => $machine->machine_code,
                'name' => $machine->machine_name,
                'location' => $machine->location,
            ] : null,
            'detected_at' => $latestIso,
            'detected_at_label' => $detectedAt ? $detectedAt->format('H:i') . ' WIB' : null,
            'slots' => $slots,
        ];
    }
}
