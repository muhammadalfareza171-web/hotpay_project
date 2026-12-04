<?php

namespace App\Services\Operator;

use App\Models\MachineSlot;
use App\Models\Notification;
use App\Models\User;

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

        foreach (User::operators()->where('is_active', true)->get() as $operator) {
            $unread = Notification::where('user_id', $operator->user_id)
                ->where('slot_id', $slot->slot_id)
                ->where('type', $content['type'])
                ->where('is_read', false)
                ->first();

            if ($unread) {
                // Perbarui angka (mis. sisa 3 -> 2) tanpa membuat notifikasi dobel.
                $unread->update(['title' => $content['title'], 'message' => $content['message']]);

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
        }
    }

    /** Tutup (tandai dibaca) notifikasi belum-dibaca untuk slot dengan jenis tertentu. */
    public function resolveFor(MachineSlot $slot, array $types): void
    {
        if ($types === []) {
            return;
        }

        Notification::where('slot_id', $slot->slot_id)
            ->whereIn('type', $types)
            ->where('is_read', false)
            ->update(['is_read' => true, 'read_at' => now()]);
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

    public function unreadCountFor(User $operator): int
    {
        return Notification::where(fn ($q) => $q->where('user_id', $operator->user_id)->orWhereNull('user_id'))
            ->where('is_read', false)
            ->count();
    }
}
