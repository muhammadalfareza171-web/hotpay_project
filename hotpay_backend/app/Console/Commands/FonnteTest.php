<?php

namespace App\Console\Commands;

use App\Services\Whatsapp\FonnteService;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Http;

/**
 * Uji koneksi Fonnte langsung dari terminal, tanpa aplikasi Flutter.
 *
 *   php artisan fonnte:test 08123456789
 *   php artisan fonnte:test 08123456789 --otp     (kirim OTP sungguhan via alur register)
 */
class FonnteTest extends Command
{
    protected $signature = 'fonnte:test {phone : Nomor WhatsApp tujuan (08xx / 628xx)} {--otp : Kirim lewat alur OTP asli (tersimpan di tabel otps)}';

    protected $description = 'Cek token Fonnte, status device, lalu kirim pesan uji ke nomor WhatsApp';

    public function handle(FonnteService $fonnte): int
    {
        $token = (string) config('fonnte.token');

        if (! $fonnte->hasValidToken()) {
            $this->error('FONNTE_TOKEN kosong / masih placeholder di .env. Isi lalu jalankan: php artisan config:clear');
            return self::FAILURE;
        }

        $this->info('Token terbaca (' . strlen($token) . ' karakter). Memeriksa status device...');

        try {
            $device = Http::withHeaders(['Authorization' => $token])->timeout(15)->post('https://api.fonnte.com/device');
            $this->line('HTTP ' . $device->status() . ' → ' . $device->body());
        } catch (\Throwable $e) {
            $this->error('Tidak bisa menghubungi api.fonnte.com: ' . $e->getMessage());
            return self::FAILURE;
        }

        $phone = $fonnte->formatPhoneNumber($this->argument('phone'));
        $this->info("Mengirim ke {$phone} ...");

        if ($this->option('otp')) {
            $result = $fonnte->sendOtp($phone, 'register');
            $this->line(json_encode($result, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT));
            return ($result['success'] ?? false) ? self::SUCCESS : self::FAILURE;
        }

        try {
            $res = Http::withHeaders(['Authorization' => $token])->asForm()->timeout(15)->post(
                (string) config('fonnte.api_url'),
                ['target' => $phone, 'message' => 'Tes HotPay: koneksi Fonnte berhasil ✅', 'countryCode' => '62']
            );
        } catch (\Throwable $e) {
            $this->error('Gagal mengirim: ' . $e->getMessage());
            return self::FAILURE;
        }

        $this->line('HTTP ' . $res->status() . ' → ' . $res->body());
        $ok = $res->successful() && ($res->json('status') === true);
        $ok ? $this->info('Fonnte menerima pesan. Cek WhatsApp di nomor tujuan.') : $this->error('Fonnte menolak pesan. Baca "reason" di atas.');

        return $ok ? self::SUCCESS : self::FAILURE;
    }
}
