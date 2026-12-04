<?php

namespace App\Services\Whatsapp;

use App\Models\MachineSlot;
use App\Models\User;
use App\Support\PhoneNumber;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Log;

/**
 * Mengirim notifikasi operasional ke WhatsApp operator (pelengkap KF10).
 *
 * Nomor tujuan SELALU dari database (users.phone, role operator, aktif). Operator tidak
 * mendaftar sendiri; akunnya dibuat developer (php artisan operator:create), jadi begitu
 * akun ada, nomornya otomatis menerima peringatan stok tanpa konfigurasi tambahan.
 *
 * Prinsip:
 *  - Kegagalan WhatsApp TIDAK PERNAH menggagalkan transaksi / restok (semua dibungkus try-catch).
 *  - Dari permintaan HTTP, pesan dikirim SETELAH respons dikirim ke klien (tidak memperlambat
 *    pembayaran). Dari konsol (artisan / scheduler / tes) dikirim langsung.
 *  - Ada jeda (cooldown) per operator + slot + jenis supaya tidak spam.
 */
class OperatorWhatsappNotifier
{
    public function enabled(): bool
    {
        return (bool) config('fonnte.operator_alerts.enabled', true);
    }

    /** Operator aktif yang punya nomor WhatsApp valid di database. */
    public function recipients(): Collection
    {
        return User::operators()
            ->where('is_active', true)
            ->whereNotNull('phone')
            ->get()
            ->filter(fn (User $u) => $this->hasUsablePhone($u))
            ->values();
    }

    public function hasUsablePhone(User $operator): bool
    {
        $digits = PhoneNumber::normalize((string) $operator->phone);

        return (bool) preg_match('/^62\d{8,13}$/', $digits);
    }

    /**
     * Kirim peringatan stok untuk satu slot ke operator yang BARU mendapat notifikasi tersebut.
     *
     * @param  Collection<int, User>  $operators
     * @param  array{type: string, title: string, message: string}  $content
     */
    public function alertStock(Collection $operators, MachineSlot $slot, array $content): void
    {
        if (! $this->enabled() || $operators->isEmpty()) {
            return;
        }

        $slot->loadMissing(['product', 'machine']);
        $slotId = $slot->slot_id;

        $this->defer(function () use ($operators, $slot, $content, $slotId) {
            foreach ($operators as $operator) {
                if (! $this->hasUsablePhone($operator) || ! $operator->is_active) {
                    continue;
                }
                if (! $this->passCooldown($operator->user_id, $slotId, $content['type'])) {
                    continue;
                }

                $this->send($operator, $this->stockMessage($operator, $slot, $content));
            }
        });
    }

    /** Pesan bebas penting (mis. pembayaran perlu refund) ke semua operator aktif. Tanpa jeda per slot. */
    public function alertPaymentIssue(string $message): void
    {
        if (! $this->enabled()) {
            return;
        }

        $this->defer(function () use ($message) {
            foreach ($this->recipients() as $operator) {
                $this->send($operator, $message);
            }
        });
    }

    /**
     * Rekap slot yang saat ini menipis / habis untuk satu operator.
     *
     * @return bool true bila ada pesan yang dikirim
     */
    public function sendDigest(User $operator, ?string $intro = null): bool
    {
        if (! $this->enabled() || ! $operator->is_active || ! $this->hasUsablePhone($operator)) {
            return false;
        }

        $lines = $this->problemSlotLines();
        if ($lines === []) {
            return false;
        }

        $message = "📋 *REKAP STOK HOTPAY*\n\n"
            . 'Halo ' . $this->firstName($operator) . ",\n"
            . ($intro ? $intro . "\n\n" : "berikut slot yang masih perlu diisi ulang:\n\n")
            . implode("\n", $lines) . "\n\n"
            . "Buka aplikasi operator untuk melakukan restok.\n\n"
            . '_HotPay - Notifikasi Operasional_';

        return $this->send($operator, $message);
    }

    /** Pesan sambutan untuk operator yang baru didaftarkan developer. Tanpa kata sandi. */
    public function sendWelcome(User $operator): bool
    {
        if (! $this->enabled() || ! $this->hasUsablePhone($operator)) {
            return false;
        }

        $message = "👋 *AKUN OPERATOR HOTPAY*\n\n"
            . 'Halo ' . $this->firstName($operator) . ",\n"
            . "Nomor ini sudah didaftarkan sebagai operator HotPay.\n"
            . "Masuk ke aplikasi dengan nomor ini dan kata sandi yang diberikan developer.\n\n"
            . "Peringatan stok menipis / habis akan dikirim ke WhatsApp ini.\n\n"
            . '_HotPay - Notifikasi Operasional_';

        return $this->send($operator, $message);
    }

    // ------------------------------------------------------------------ pesan

    public function stockMessage(User $operator, MachineSlot $slot, array $content): string
    {
        $slot->loadMissing(['product', 'machine']);

        $isOut = $content['type'] === 'out_of_stock';
        $machine = $slot->machine?->machine_name ?? $slot->machine?->machine_code ?? 'Kios';
        $location = trim((string) $slot->machine?->location);

        $text = ($isOut ? "🚨 *STOK HABIS*" : "⚠️ *STOK MENIPIS*") . "\n\n"
            . 'Halo ' . $this->firstName($operator) . ",\n"
            . "Menu: *{$slot->product?->product_name}*\n"
            . "Slot: *{$slot->slot_code}* ({$machine})\n"
            . "Sisa: *{$slot->stock_qty}* dari {$slot->max_capacity} porsi\n";

        if ($location !== '') {
            $text .= "Lokasi: {$location}\n";
        }

        $text .= "\n" . ($isOut
            ? 'Slot tidak bisa dipesan pelanggan sampai diisi ulang. Segera lakukan restok.'
            : "Segera lakukan restok sebelum habis (ambang batas {$slot->low_stock_threshold} porsi).");

        return $text . "\n\n_HotPay - Notifikasi Operasional_";
    }

    /** @return list<string> */
    protected function problemSlotLines(): array
    {
        return MachineSlot::with(['product', 'machine'])
            ->where('is_active', true)
            ->whereNotNull('product_id')
            ->whereColumn('stock_qty', '<=', 'low_stock_threshold')
            ->orderBy('machine_id')
            ->orderBy('slot_code')
            ->limit(30)
            ->get()
            ->map(function (MachineSlot $s) {
                $icon = (int) $s->stock_qty === 0 ? '🚨' : '⚠️';
                $state = (int) $s->stock_qty === 0 ? 'HABIS' : "sisa {$s->stock_qty}/{$s->max_capacity}";

                return "{$icon} {$s->slot_code} - {$s->product?->product_name}: {$state}";
            })
            ->all();
    }

    // ------------------------------------------------------------- internal

    protected function send(User $operator, string $message): bool
    {
        try {
            $result = app(FonnteService::class)->sendMessage((string) $operator->phone, $message);

            if (! ($result['status'] ?? false)) {
                Log::warning("WhatsApp operator #{$operator->user_id} gagal dikirim: "
                    . ($result['reason'] ?? $result['error'] ?? 'tidak diketahui'));
            }

            return (bool) ($result['status'] ?? false);
        } catch (\Throwable $e) {
            Log::error("WhatsApp operator #{$operator->user_id} exception: " . $e->getMessage());

            return false;
        }
    }

    /** true = boleh kirim. Mencatat waktu kirim agar pesan yang sama tidak diulang dalam jeda. */
    protected function passCooldown(int $userId, int $slotId, string $type): bool
    {
        $minutes = (int) config('fonnte.operator_alerts.cooldown_minutes', 120);
        if ($minutes <= 0) {
            return true;
        }

        try {
            return Cache::add("operator-wa:{$userId}:{$slotId}:{$type}", 1, now()->addMinutes($minutes));
        } catch (\Throwable $e) {
            // Cache bermasalah: lebih baik kirim peringatan daripada menelannya.
            Log::warning('Cooldown WhatsApp operator dilewati: ' . $e->getMessage());

            return true;
        }
    }

    /** Jalankan setelah respons HTTP terkirim; langsung bila dari konsol. */
    protected function defer(\Closure $job): void
    {
        $safe = function () use ($job) {
            try {
                $job();
            } catch (\Throwable $e) {
                Log::error('Pengiriman WhatsApp operator gagal: ' . $e->getMessage());
            }
        };

        if (app()->runningInConsole()) {
            $safe();

            return;
        }

        app()->terminating($safe);
    }

    protected function firstName(User $operator): string
    {
        $name = trim((string) $operator->full_name);

        return $name === '' ? 'Operator' : (explode(' ', $name)[0] ?: 'Operator');
    }
}
