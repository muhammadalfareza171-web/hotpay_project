<?php

namespace App\Console\Commands;

use App\Models\MachineSlot;
use App\Services\Operator\NotificationService;
use Illuminate\Console\Command;

/**
 * Hanya untuk uji tampilan (bukan production): menurunkan stok dua slot supaya banner "Stok Menipis"
 * dan pop-up "Stok Kritis!" muncul dengan data nyata dari database.
 *
 *   php artisan hotpay:demo-low-stock           slot pertama = 0 (habis), slot kedua = 2 porsi
 *   php artisan hotpay:demo-low-stock --reset   semua slot aktif diisi penuh kembali
 */
class DemoLowStock extends Command
{
    protected $signature = 'hotpay:demo-low-stock {--reset : Isi penuh semua slot aktif}';

    protected $description = 'Simulasi stok menipis/habis untuk menguji UI operator (nonaktif di production)';

    public function handle(NotificationService $notifications): int
    {
        if (app()->isProduction()) {
            $this->error('Perintah ini dinonaktifkan di production.');

            return self::FAILURE;
        }

        $slots = MachineSlot::where('is_active', true)->whereNotNull('product_id')->orderBy('slot_code')->get();

        if ($slots->isEmpty()) {
            $this->warn('Belum ada slot berisi menu.');

            return self::FAILURE;
        }

        if ($this->option('reset')) {
            foreach ($slots as $slot) {
                $slot->update(['stock_qty' => $slot->max_capacity, 'updated_at' => now()]);
                $notifications->syncSlotStockNotification($slot->fresh());
            }
            $this->info('Semua slot aktif diisi penuh.');

            return self::SUCCESS;
        }

        foreach ($slots->take(2)->values() as $i => $slot) {
            $qty = $i === 0 ? 0 : min(2, (int) $slot->low_stock_threshold ?: 2);
            $slot->update(['stock_qty' => $qty, 'updated_at' => now()]);
            $notifications->syncSlotStockNotification($slot->fresh());
            $this->line("Slot {$slot->slot_code} ({$slot->product?->product_name}) -> {$qty} porsi");
        }
        $this->info('Selesai. Tarik layar dashboard untuk memuat ulang.');

        return self::SUCCESS;
    }
}
