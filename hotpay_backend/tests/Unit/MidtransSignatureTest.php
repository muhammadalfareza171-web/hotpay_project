<?php

namespace Tests\Unit;

use App\Services\Payment\MidtransService;
use Tests\TestCase;

/**
 * Unit Test #6 - MidtransService::verifySignature (validasi tanda tangan webhook pembayaran).
 * Jalankan: php artisan test --filter=MidtransSignatureTest
 */
class MidtransSignatureTest extends TestCase
{
    private const SERVER_KEY = 'SB-Mid-server-TESTKEY';

    private function service(string $serverKey = self::SERVER_KEY, string $signatureKey = ''): MidtransService
    {
        config(['midtrans.server_key' => $serverKey, 'midtrans.signature_key' => $signatureKey]);

        return new MidtransService();
    }

    private function sign(string $orderId, string $status, string $amount, string $key = self::SERVER_KEY): string
    {
        return hash('sha512', $orderId . $status . $amount . $key);
    }

    public function test_signature_yang_benar_diterima(): void
    {
        $signature = $this->sign('TRX-001', '200', '18000.00');

        $this->assertTrue($this->service()->verifySignature('TRX-001', '200', '18000.00', $signature));
    }

    public function test_signature_huruf_besar_tetap_diterima(): void
    {
        $signature = strtoupper($this->sign('TRX-001', '200', '18000.00'));

        $this->assertTrue($this->service()->verifySignature('TRX-001', '200', '18000.00', $signature));
    }

    public function test_signature_palsu_ditolak(): void
    {
        $this->assertFalse($this->service()->verifySignature('TRX-001', '200', '18000.00', 'signature-palsu'));
    }

    public function test_nominal_berubah_membuat_signature_ditolak(): void
    {
        $signature = $this->sign('TRX-001', '200', '18000.00');

        $this->assertFalse($this->service()->verifySignature('TRX-001', '200', '1.00', $signature));
    }

    public function test_tanpa_server_key_semua_signature_ditolak(): void
    {
        $service = $this->service('');
        $signature = $this->sign('TRX-001', '200', '18000.00', '');

        $this->assertFalse($service->hasValidCredentials());
        $this->assertFalse($service->verifySignature('TRX-001', '200', '18000.00', $signature));
    }

    public function test_signature_key_khusus_juga_diterima(): void
    {
        $service = $this->service(self::SERVER_KEY, 'SIGNATURE-SECRET');
        $signature = $this->sign('TRX-001', '200', '18000.00', 'SIGNATURE-SECRET');

        $this->assertTrue($service->verifySignature('TRX-001', '200', '18000.00', $signature));
    }
}
