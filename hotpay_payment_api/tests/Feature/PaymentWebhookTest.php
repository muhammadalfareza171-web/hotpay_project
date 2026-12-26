<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Feature Test - Controller tambahan #2: Webhook\MidtransController (callback pembayaran).
 * Menguji respons 400 (payload tidak lengkap), 403 (signature palsu) dan 404 (order tidak ada).
 * Jalankan: php artisan test --filter=PaymentWebhookTest
 */
class PaymentWebhookTest extends TestCase
{
    use RefreshDatabase;

    private const SERVER_KEY = 'SB-Mid-server-TESTKEY';

    protected function setUp(): void
    {
        parent::setUp();

        config(['midtrans.server_key' => self::SERVER_KEY, 'midtrans.signature_key' => '']);
    }

    private function payload(array $override = []): array
    {
        $base = [
            'order_id' => 'TRX-TIDAK-ADA',
            'status_code' => '200',
            'gross_amount' => '18000.00',
            'transaction_status' => 'settlement',
            'transaction_id' => 'mid-123',
        ];
        $data = array_merge($base, $override);
        $data['signature_key'] ??= hash('sha512', $data['order_id'] . $data['status_code'] . $data['gross_amount'] . self::SERVER_KEY);

        return $data;
    }

    public function test_payload_tidak_lengkap_mengembalikan_400(): void
    {
        $response = $this->postJson('/api/payments/callback', ['order_id' => 'TRX-1']);

        $response->assertStatus(400)->assertJson(['status' => 'error', 'message' => 'Payload notifikasi tidak lengkap.']);
        $this->assertDatabaseCount('payment_callbacks', 0);
    }

    public function test_signature_palsu_ditolak_403_dan_dicatat_sebagai_rejected(): void
    {
        $response = $this->postJson('/api/payments/callback', $this->payload(['signature_key' => 'signature-palsu']));

        $response->assertStatus(403)->assertJson(['message' => 'Invalid signature']);
        $this->assertDatabaseHas('payment_callbacks', ['signature_valid' => false, 'verification_status' => 'rejected']);
    }

    public function test_signature_benar_tetapi_order_tidak_ditemukan_404(): void
    {
        $response = $this->postJson('/api/payments/callback', $this->payload());

        $response->assertNotFound()->assertJson(['message' => 'Transaction not found']);
        $this->assertDatabaseHas('payment_callbacks', ['signature_valid' => true, 'verification_status' => 'verified']);
        $this->assertDatabaseCount('payment_callbacks', 1);
    }
}
