<?php

namespace App\Services\Whatsapp;

use App\Models\Otp;
use App\Support\PhoneNumber;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class FonnteService
{
    /** Jeda minimal antar permintaan OTP untuk nomor + aksi yang sama (detik). */
    public const RESEND_COOLDOWN_SECONDS = 60;
    public const MAX_VERIFY_ATTEMPTS = 5;

    protected string $token;
    protected string $apiUrl;
    protected int $expiryMinutes;
    protected int $otpDigits;

    public function __construct()
    {
        $this->token = (string) config('fonnte.token', '');
        $this->apiUrl = (string) config('fonnte.api_url', 'https://api.fonnte.com/send');
        $this->expiryMinutes = (int) config('fonnte.otp_expiry_minutes', 5);
        $this->otpDigits = (int) config('fonnte.otp_digits', 4);
    }

    public function hasValidToken(): bool
    {
        return $this->token !== '' && ! str_contains($this->token, 'your_fonnte_token');
    }

    /** Mock hanya boleh dipakai di luar production dan hanya bila token Fonnte belum diisi. */
    public function isMockMode(): bool
    {
        return ! $this->hasValidToken() && ! app()->isProduction();
    }

    /** Normalisasi ke format 62xxxxxxxxxx. */
    public function formatPhoneNumber(string $phone): string
    {
        return PhoneNumber::normalize($phone);
    }

    public function maskPhoneNumber(string $phone): string
    {
        $digits = preg_replace('/[^0-9]/', '', $phone);
        if (strlen($digits) <= 6) {
            return $phone;
        }

        return substr($digits, 0, 4) . '****' . substr($digits, -3);
    }

    /**
     * Kirim pesan WhatsApp lewat Fonnte.
     * Keberhasilan ditentukan dari respons Fonnte (status === true), bukan sekadar HTTP 200.
     */
    public function sendMessage(string $targetPhone, string $message): array
    {
        $formattedPhone = $this->formatPhoneNumber($targetPhone);

        if (! $this->hasValidToken()) {
            if (app()->isProduction()) {
                Log::error('FONNTE_TOKEN belum diisi di production; pesan tidak dikirim.');
                return ['status' => false, 'is_mock' => false, 'error' => 'Token Fonnte belum dikonfigurasi.'];
            }

            Log::info("Fonnte WA (simulasi, token belum diisi) ke {$formattedPhone}: {$message}");
            return ['status' => true, 'is_mock' => true];
        }

        try {
            $response = Http::withHeaders(['Authorization' => $this->token])
                ->asForm()
                ->timeout(15)
                ->post($this->apiUrl, [
                    'target' => $formattedPhone,
                    'message' => $message,
                    'countryCode' => '62',
                ]);

            $json = $response->json() ?? [];
            $ok = $response->successful() && ($json['status'] ?? false) === true;

            if (! $ok) {
                Log::warning('Fonnte menolak pengiriman: ' . $response->body());
            }

            return [
                'status' => $ok,
                'is_mock' => false,
                'reason' => $json['reason'] ?? null,
            ];
        } catch (\Throwable $e) {
            Log::error('Fonnte WA exception: ' . $e->getMessage());
            return ['status' => false, 'is_mock' => false, 'error' => $e->getMessage()];
        }
    }

    /**
     * Buat OTP, simpan, kirim via WhatsApp.
     *
     * @return array{success: bool, message: string, retry_after?: int, phone_masked?: string, expires_in_seconds?: int, is_mock?: bool, debug_otp?: string}
     */
    public function sendOtp(string $phone, string $action = 'register'): array
    {
        $formattedPhone = $this->formatPhoneNumber($phone);

        // Cooldown anti-spam (melindungi kuota Fonnte & nomor korban).
        $latest = Otp::where('phone', $formattedPhone)
            ->where('action', $action)
            ->latest('created_at')
            ->first();

        if ($latest && $latest->created_at && $latest->created_at->diffInSeconds(now(), true) < self::RESEND_COOLDOWN_SECONDS) {
            $retryAfter = self::RESEND_COOLDOWN_SECONDS - (int) $latest->created_at->diffInSeconds(now(), true);
            return [
                'success' => false,
                'retry_after' => max(1, $retryAfter),
                'message' => 'Tunggu beberapa saat sebelum meminta kode OTP baru.',
            ];
        }

        Otp::where('phone', $formattedPhone)
            ->where('action', $action)
            ->where('status', 'pending')
            ->update(['status' => 'expired']);

        $otpCode = (string) random_int(10 ** ($this->otpDigits - 1), (10 ** $this->otpDigits) - 1);

        $otp = Otp::create([
            'phone' => $formattedPhone,
            'otp_code' => $otpCode,
            'action' => $action,
            'status' => 'pending',
            'attempts' => 0,
            'expires_at' => now()->addMinutes($this->expiryMinutes),
        ]);

        $message = "🔐 *KODE VERIFIKASI HOTPAY*\n\n"
            . "Kode OTP Anda: *{$otpCode}*\n\n"
            . "Jangan berikan kode ini kepada siapa pun. Berlaku {$this->expiryMinutes} menit.\n\n"
            . '_HotPay - Mesin Penjual Makanan Panas Otomatis_';

        $send = $this->sendMessage($formattedPhone, $message);

        if (! ($send['status'] ?? false)) {
            $otp->update(['status' => 'failed']);
            return [
                'success' => false,
                'message' => 'Gagal mengirim kode OTP ke WhatsApp. Pastikan nomor aktif di WhatsApp lalu coba lagi.',
            ];
        }

        $result = [
            'success' => true,
            'phone_masked' => $this->maskPhoneNumber($formattedPhone),
            'expires_in_seconds' => $this->expiryMinutes * 60,
            'is_mock' => (bool) ($send['is_mock'] ?? false),
            'message' => 'Kode OTP telah dikirim ke WhatsApp Anda.',
        ];

        // Kode hanya dikembalikan di API jika Fonnte belum dikonfigurasi (mock) di luar production.
        if ($result['is_mock']) {
            $result['debug_otp'] = $otpCode;
        }

        return $result;
    }

    /**
     * Verifikasi OTP. Hanya OTP dengan aksi yang sama yang dianggap sah.
     */
    public function verifyOtp(string $phone, string $otpCode, string $action = 'register'): array
    {
        $formattedPhone = $this->formatPhoneNumber($phone);

        return DB::transaction(function () use ($formattedPhone, $otpCode, $action) {
            $otp = Otp::where('phone', $formattedPhone)
                ->where('action', $action)
                ->where('status', 'pending')
                ->latest('created_at')
                ->lockForUpdate()
                ->first();

            if (! $otp) {
                return ['success' => false, 'message' => 'Kode OTP tidak ditemukan atau sudah kedaluwarsa. Silakan minta kode baru.'];
            }

            if ($otp->isExpired()) {
                $otp->update(['status' => 'expired']);
                return ['success' => false, 'message' => 'Kode OTP telah kedaluwarsa. Silakan minta kode baru.'];
            }

            $attempts = $otp->attempts + 1;

            if (! hash_equals((string) $otp->otp_code, trim($otpCode))) {
                $otp->update([
                    'attempts' => $attempts,
                    'status' => $attempts >= self::MAX_VERIFY_ATTEMPTS ? 'failed' : 'pending',
                ]);

                return [
                    'success' => false,
                    'message' => $attempts >= self::MAX_VERIFY_ATTEMPTS
                        ? 'Terlalu banyak percobaan salah. Silakan minta kode baru.'
                        : 'Kode OTP tidak sesuai. Periksa pesan WhatsApp Anda.',
                ];
            }

            $otp->update([
                'attempts' => $attempts,
                'status' => 'verified',
                'verified_at' => now(),
            ]);

            return ['success' => true, 'message' => 'Verifikasi OTP berhasil.', 'phone' => $formattedPhone];
        });
    }

    public function sendOrderReceipt(string $targetPhone, string $orderCode, float $totalAmount, string $machineCode, string $productName): void
    {
        $amountFormatted = 'Rp ' . number_format($totalAmount, 0, ',', '.');

        $message = "🎉 *PEMBAYARAN HOTPAY BERHASIL!*\n\n"
            . "Nomor Pesanan: *{$orderCode}*\n"
            . "Menu: *{$productName}*\n"
            . "Total: *{$amountFormatted}*\n"
            . "Mesin: *{$machineCode}*\n\n"
            . "Makanan Anda sedang dipanaskan otomatis oleh mesin.\n"
            . "Silakan tunggu di depan mesin, pesanan akan segera keluar!\n\n"
            . '_Terima kasih telah menikmati sajian hangat HotPay!_';

        $this->sendMessage($targetPhone, $message);
    }
}
