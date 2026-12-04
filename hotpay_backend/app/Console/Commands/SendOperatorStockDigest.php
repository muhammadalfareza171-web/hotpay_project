<?php

namespace App\Console\Commands;

use App\Services\Whatsapp\OperatorWhatsappNotifier;
use Illuminate\Console\Command;

/**
 * Rekap WhatsApp harian: slot yang MASIH menipis / habis, dikirim ke semua operator aktif.
 * Terjadwal tiap hari (lihat routes/console.php). Aman dijalankan manual:
 *
 *   php artisan operator:stock-digest
 */
class SendOperatorStockDigest extends Command
{
    protected $signature = 'operator:stock-digest';

    protected $description = 'Kirim rekap WhatsApp slot yang masih menipis / habis ke operator';

    public function handle(OperatorWhatsappNotifier $whatsapp): int
    {
        if (! $whatsapp->enabled()) {
            $this->warn('OPERATOR_WA_ALERTS dimatikan. Tidak ada pesan dikirim.');

            return self::SUCCESS;
        }

        $sent = 0;
        foreach ($whatsapp->recipients() as $operator) {
            if ($whatsapp->sendDigest($operator, 'rekap pagi: slot berikut masih menipis / habis:')) {
                $sent++;
            }
        }

        $this->info("Rekap stok terkirim ke {$sent} operator.");

        return self::SUCCESS;
    }
}
