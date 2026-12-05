<?php

namespace App\Services\Payment;

use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class MidtransService
{
    protected string $serverKey;
    protected string $clientKey;
    protected bool $isProduction;
    protected string $apiUrl;
    protected string $snapUrl;

    public function __construct()
    {
        $this->serverKey = (string) config('midtrans.server_key', '');
        $this->clientKey = (string) config('midtrans.client_key', '');
        $this->serverKey = trim($this->serverKey);

        // Environment mengikuti prefix kunci (SB- = sandbox) agar tidak terjadi "Unauthorized"
        // akibat kunci sandbox dipakai ke endpoint production atau sebaliknya.
        $this->isProduction = $this->serverKey !== ''
            ? ! str_starts_with($this->serverKey, 'SB-')
            : (bool) config('midtrans.is_production', false);
        $this->apiUrl = $this->isProduction
            ? 'https://api.midtrans.com/v2'
            : 'https://api.sandbox.midtrans.com/v2';
        $this->snapUrl = $this->isProduction
            ? 'https://app.midtrans.com/snap/v1'
            : 'https://app.sandbox.midtrans.com/snap/v1';
    }

    public function isProduction(): bool
    {
        return $this->isProduction;
    }

    /**
     * "Dunia" pembayaran saat ini:
     *  - mock       : tanpa kunci Midtrans (QR palsu, dilunasi tombol simulasi lokal)
     *  - sandbox    : kunci SB-... (QR asli Midtrans, uang tidak nyata, dilunasi lewat Midtrans Simulator)
     *  - production : kunci production (uang nyata)
     */
    public function environment(): string
    {
        if (! $this->hasValidCredentials()) {
            return 'mock';
        }

        return $this->isProduction ? 'production' : 'sandbox';
    }

    /** Fallback ke QR simulasi hanya bila diizinkan eksplisit dan bukan production. */
    protected function mockFallbackAllowed(): bool
    {
        return ! $this->isProduction && (bool) config('midtrans.mock_fallback', false);
    }

    /**
     * Check if genuine Midtrans API keys are provided
     */
    public function hasValidCredentials(): bool
    {
        return !empty($this->serverKey) && !str_contains($this->serverKey, 'xxxxxxxx');
    }

    /**
     * Basic Auth header for Midtrans
     */
    protected function getAuthHeaders(): array
    {
        return [
            'Accept' => 'application/json',
            'Content-Type' => 'application/json',
            'Authorization' => 'Basic ' . base64_encode($this->serverKey . ':'),
        ];
    }

    /**
     * Generate dynamic QRIS via Midtrans Core API (/v2/charge)
     *
     * @param string $orderCode
     * @param float|int $grossAmount
     * @param array $items
     * @param array $customer
     * @return array
     */
    public function createQrisTransaction(string $orderCode, float|int $grossAmount, array $items = [], array $customer = []): array
    {
        if (!$this->hasValidCredentials()) {
            if (app()->isProduction()) {
                return ['success' => false, 'message' => 'Kunci Midtrans belum dikonfigurasi.'];
            }
            // Pengembangan lokal tanpa kunci: QR simulasi (bisa dibayar lewat endpoint simulasi).
            return $this->mockQrisResponse($orderCode, $grossAmount);
        }

        $payload = [
            'payment_type' => 'qris',
            'transaction_details' => [
                'order_id' => $orderCode,
                'gross_amount' => (int) round($grossAmount),
            ],
            'qris' => [
                'acquirer' => 'gopay',
            ],
            'custom_expiry' => [
                'expiry_duration' => 15,
                'unit' => 'minute',
            ],
        ];

        if (!empty($items)) {
            $payload['item_details'] = $items;
        }

        $customer = array_filter($customer, fn ($v) => $v !== null && $v !== '');
        if (!empty($customer)) {
            $payload['customer_details'] = $customer;
        }

        try {
            $response = Http::withHeaders($this->getAuthHeaders())
                ->timeout(20)
                ->post("{$this->apiUrl}/charge", $payload);

            $body = $response->json();
            $midtransCode = (string) ($body['status_code'] ?? '');
            // Core API kerap membalas HTTP 200 dengan status_code 4xx/5xx di body, jadi cek keduanya.
            $accepted = $response->successful() && in_array($midtransCode, ['', '200', '201'], true);

            if ($accepted) {
                $data = $response->json();

                // Extract QR code image URL from actions:
                // Midtrans v4/modern menyertakan 'generate-qr-code-v2' (URL PNG aktif).
                // Versi lama 'generate-qr-code' di sandbox mengembalikan 404.
                $qrCodeUrl = null;
                if (!empty($data['actions'])) {
                    foreach ($data['actions'] as $action) {
                        if (isset($action['name']) && $action['name'] === 'generate-qr-code-v2') {
                            $qrCodeUrl = $action['url'];
                            break;
                        }
                    }
                    if (!$qrCodeUrl) {
                        foreach ($data['actions'] as $action) {
                            if (isset($action['name']) && $action['name'] === 'generate-qr-code') {
                                $qrCodeUrl = $action['url'];
                                break;
                            }
                        }
                    }
                }

                // Jangan kirim qr_string ke layanan pihak ketiga (api.qrserver.com);
                // aplikasi Flutter merender QR langsung dari qr_string secara lokal.

                return [
                    'success' => true,
                    'is_mock' => false,
                    'order_id' => $orderCode,
                    'transaction_id' => $data['transaction_id'] ?? null,
                    'gross_amount' => $grossAmount,
                    'payment_type' => 'qris',
                    'transaction_status' => $data['transaction_status'] ?? 'pending',
                    'qr_string' => $data['qr_string'] ?? null,
                    'qr_code_url' => $qrCodeUrl,
                    'expiry_time' => $data['expiry_time'] ?? now()->addMinutes(15)->toDateTimeString(),
                    'raw' => $data,
                ];
            }

            Log::warning('Midtrans QRIS Charge failed [' . ($this->isProduction ? 'production' : 'sandbox') . ', HTTP ' . $response->status() . ']: ' . $response->body());

            if ($this->mockFallbackAllowed()) {
                Log::warning('Fallback ke Mock QRIS (MIDTRANS_MOCK_FALLBACK=true).');
                return $this->mockQrisResponse($orderCode, $grossAmount, $body);
            }

            return [
                'success' => false,
                'message' => $this->explainChargeError($response->status(), $body),
            ];
        } catch (\Throwable $e) {
            Log::error('Midtrans QRIS Charge Exception: ' . $e->getMessage());

            if ($this->mockFallbackAllowed()) {
                Log::warning('Fallback ke Mock QRIS (MIDTRANS_MOCK_FALLBACK=true).');
                return $this->mockQrisResponse($orderCode, $grossAmount, ['exception' => $e->getMessage()]);
            }

            return ['success' => false, 'message' => 'Tidak dapat terhubung ke Midtrans.'];
        }
    }

    /** Pesan error yang membantu mendiagnosis penyebab charge ditolak (tercatat di log & respons API). */
    protected function explainChargeError(int $httpStatus, ?array $body): string
    {
        $msg = (string) ($body['status_message'] ?? $body['error'] ?? $body['error_messages'][0] ?? '');
        $code = (string) ($body['status_code'] ?? $httpStatus);

        if ($httpStatus === 401 || $code === '401' || stripos($msg, 'unauthorized') !== false) {
            return 'Midtrans menolak Server Key (401 Unauthorized). Pastikan MIDTRANS_SERVER_KEY memakai Server Key '
                . 'dari Settings > Access Keys pada environment yang sama (' . ($this->isProduction ? 'Production' : 'Sandbox') . ').';
        }

        if ($code === '402' || stripos($msg, 'payment channel is not activated') !== false) {
            return 'Channel QRIS belum aktif di akun Midtrans Anda (' . ($this->isProduction ? 'Production' : 'Sandbox')
                . '). Aktifkan di Settings > Payment > QRIS, lalu coba lagi.';
        }

        return $msg !== '' ? "Midtrans: {$msg} (kode {$code})" : 'Midtrans menolak pembuatan QRIS.';
    }

    /**
     * Generate Snap Token & Redirect URL (/snap/v1/transactions)
     */
    public function createSnapTransaction(string $orderCode, float|int $grossAmount, array $items = [], array $customer = []): array
    {
        if (!$this->hasValidCredentials()) {
            return [
                'success' => true,
                'is_mock' => true,
                'token' => 'dummy_snap_token_' . md5($orderCode),
                'redirect_url' => "https://app.sandbox.midtrans.com/snap/v2/vtweb/dummy-{$orderCode}",
            ];
        }

        $payload = [
            'transaction_details' => [
                'order_id' => $orderCode,
                'gross_amount' => (int) round($grossAmount),
            ],
            'item_details' => $items,
            'customer_details' => $customer,
        ];

        try {
            $response = Http::withHeaders($this->getAuthHeaders())
                ->timeout(15)
                ->post("{$this->snapUrl}/transactions", $payload);

            if ($response->successful()) {
                $data = $response->json();
                return [
                    'success' => true,
                    'is_mock' => false,
                    'token' => $data['token'] ?? null,
                    'redirect_url' => $data['redirect_url'] ?? null,
                    'raw' => $data,
                ];
            }

            Log::warning('Midtrans Snap error: ' . $response->body());
            return [
                'success' => false,
                'message' => $response->json('status_message') ?? 'Failed to generate Snap token',
            ];
        } catch (\Throwable $e) {
            Log::error('Midtrans Snap Exception: ' . $e->getMessage());
            return [
                'success' => false,
                'message' => $e->getMessage(),
            ];
        }
    }

    /**
     * Verify Midtrans Callback Signature
     *
     * SHA512(order_id + status_code + gross_amount + ServerKey)
     */
    public function verifySignature(string $orderId, string $statusCode, string $grossAmount, string $receivedSignature): bool
    {
        if (!$this->hasValidCredentials()) {
            return false;
        }

        // Webhook ditandatangani dengan "Signature Secret Key" (bila diisi); Server Key diterima sebagai cadangan.
        $secrets = array_values(array_unique(array_filter([
            (string) config('midtrans.signature_key', ''),
            $this->serverKey,
        ])));

        foreach ($secrets as $secret) {
            $expected = hash('sha512', $orderId . $statusCode . $grossAmount . $secret);
            if (hash_equals($expected, strtolower($receivedSignature))) {
                return true;
            }
        }

        return false;
    }

    /**
     * Check transaction status directly with Midtrans
     */
    public function checkStatus(string $orderId): array
    {
        if (!$this->hasValidCredentials()) {
            return ['status' => 'error', 'message' => 'Kunci Midtrans belum dikonfigurasi.'];
        }

        try {
            $response = Http::withHeaders($this->getAuthHeaders())
                ->timeout(10)
                ->get("{$this->apiUrl}/" . rawurlencode($orderId) . "/status");

            return $response->json() ?? [];
        } catch (\Throwable $e) {
            Log::error("Midtrans checkStatus exception for {$orderId}: " . $e->getMessage());
            return ['status' => 'error', 'message' => $e->getMessage()];
        }
    }

    /** Batalkan transaksi pending di Midtrans (POST /v2/{order_id}/cancel). */
    public function cancelTransaction(string $orderId): array
    {
        if (! $this->hasValidCredentials()) {
            return ['status_code' => '200', 'status_message' => 'Tanpa gateway: dibatalkan lokal.'];
        }
        try {
            $response = Http::withHeaders($this->getAuthHeaders())
                ->timeout(10)
                ->post("{$this->apiUrl}/" . rawurlencode($orderId) . '/cancel');

            return $response->json() ?? ['status_code' => (string) $response->status()];
        } catch (\Throwable $e) {
            Log::error("Midtrans cancel exception for {$orderId}: " . $e->getMessage());

            return ['status_code' => '500', 'status_message' => $e->getMessage()];
        }
    }

    /**
     * High-fidelity Mock QRIS payload for local testing
     */
    protected function mockQrisResponse(string $orderCode, float|int $grossAmount, ?array $errorDetails = null): array
    {
        $mockQrString = "00020101021226680016ID.CO.HOTPAY.WWW011893600918" . substr(md5($orderCode), 0, 16) . "520458125303360540" . (int)$grossAmount . "5802ID5914HOTPAY VENDING6005BATAM6304" . strtoupper(substr(md5($orderCode . time()), 0, 4));
        
        return [
            'success' => true,
            'is_mock' => true,
            'order_id' => $orderCode,
            'transaction_id' => 'MIDTRANS-MOCK-' . strtoupper(substr(md5($orderCode . time()), 0, 12)),
            'gross_amount' => $grossAmount,
            'payment_type' => 'qris',
            'transaction_status' => 'pending',
            'qr_string' => $mockQrString,
            'qr_code_url' => "https://api.qrserver.com/v1/create-qr-code/?size=300x300&data=" . urlencode($mockQrString),
            'expiry_time' => now()->addMinutes(15)->toDateTimeString(),
            'note' => 'Generated in Development/Sandbox mode (configure MIDTRANS_SERVER_KEY in .env for production Midtrans)',
            'midtrans_response' => $errorDetails,
        ];
    }
}
