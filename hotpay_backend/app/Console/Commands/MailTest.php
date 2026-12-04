<?php

namespace App\Console\Commands;

use App\Mail\ReceiptMail;
use App\Models\Transaction;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Mail;

/**
 * Uji pengiriman email langsung dari terminal, tanpa aplikasi Flutter.
 *
 *   php artisan hotpay:mail-test nama@email.com
 *   php artisan hotpay:mail-test nama@email.com --order=TRX-20261204-AB12CD   (kirim e-struk asli)
 */
class MailTest extends Command
{
    protected $signature = 'hotpay:mail-test {email : Alamat email tujuan} {--order= : Kode transaksi untuk mengirim e-struk asli}';

    protected $description = 'Cek konfigurasi SMTP lalu kirim email uji (atau e-struk asli) ke alamat tujuan';

    public function handle(): int
    {
        $mailer = (string) config('mail.default');
        $smtp = (array) config('mail.mailers.smtp');
        $password = (string) ($smtp['password'] ?? '');

        $this->info('Konfigurasi email yang terbaca:');
        $this->line("  mailer   : {$mailer}");
        $this->line('  host     : ' . ($smtp['host'] ?? '-') . ':' . ($smtp['port'] ?? '-'));
        $this->line('  username : ' . ($smtp['username'] ?? '-'));
        $this->line('  password : ' . ($password === '' ? '(KOSONG)' : strlen($password) . ' karakter'));
        $this->line('  pengirim : ' . config('mail.from.address') . ' (' . config('mail.from.name') . ')');

        if (in_array($mailer, ['log', 'array'], true)) {
            $this->warn("MAIL_MAILER={$mailer}: email TIDAK dikirim sungguhan. Ubah ke smtp di .env lalu: php artisan config:clear");
        }
        if (($smtp['host'] ?? '') === 'smtp.gmail.com' && $password !== '' && strlen($password) !== 16) {
            $this->warn('App Password Gmail seharusnya tepat 16 karakter. Buat ulang di myaccount.google.com/apppasswords.');
        }

        $to = (string) $this->argument('email');

        try {
            if ($code = $this->option('order')) {
                $trx = Transaction::with(['items.product', 'machine', 'payment'])->where('order_code', $code)->first();
                if (! $trx) {
                    $this->error("Transaksi {$code} tidak ditemukan.");

                    return self::FAILURE;
                }
                $this->info("Mengirim e-struk {$code} ke {$to} ...");
                Mail::to($to)->send(new ReceiptMail($trx));
            } else {
                $this->info("Mengirim email uji ke {$to} ...");
                Mail::raw('Tes HotPay: pengiriman email dari server berhasil.', function ($m) use ($to) {
                    $m->to($to)->subject('Tes Email HotPay');
                });
            }
        } catch (\Throwable $e) {
            $this->error('GAGAL: ' . $e->getMessage());
            $this->newLine();
            $this->line('Artinya: ' . $this->explain($e->getMessage()));

            return self::FAILURE;
        }

        $this->info('BERHASIL diserahkan ke server email. Cek inbox (dan folder spam) di ' . $to . '.');

        return self::SUCCESS;
    }

    private function explain(string $reason): string
    {
        $lower = strtolower($reason);

        return match (true) {
            str_contains($lower, 'failed to authenticate'), str_contains($lower, '535') => 'Gmail menolak MAIL_USERNAME / MAIL_PASSWORD. Pastikan Verifikasi 2 Langkah aktif, buat App Password BARU, tempel 16 karakter ke MAIL_PASSWORD, lalu php artisan config:clear.',
            str_contains($lower, 'connection could not be established'), str_contains($lower, 'timed out'), str_contains($lower, 'getaddrinfo') => 'Server tidak bisa menjangkau smtp.gmail.com:587. Periksa internet / firewall / antivirus, atau coba MAIL_PORT=465 dengan MAIL_SCHEME=smtps.',
            default => 'Lihat pesan error di atas.',
        };
    }
}
