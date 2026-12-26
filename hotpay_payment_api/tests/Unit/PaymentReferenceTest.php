<?php

namespace Tests\Unit;

use App\Services\Payment\PaymentSettlementService;
use PHPUnit\Framework\TestCase;

/**
 * Unit Test #3 - PaymentSettlementService::isMockReference (pembeda referensi pembayaran palsu/simulasi).
 * Jalankan: php artisan test --filter=PaymentReferenceTest
 */
class PaymentReferenceTest extends TestCase
{
    public function test_referensi_berawalan_midtrans_mock_dikenali_sebagai_mock(): void
    {
        $this->assertTrue(PaymentSettlementService::isMockReference('MIDTRANS-MOCK-TRX-20261201-ABC123'));
    }

    public function test_referensi_gateway_asli_bukan_mock(): void
    {
        $this->assertFalse(PaymentSettlementService::isMockReference('a1b2c3d4-real-transaction-id'));
    }

    public function test_referensi_null_bukan_mock(): void
    {
        $this->assertFalse(PaymentSettlementService::isMockReference(null));
    }

    public function test_referensi_kosong_bukan_mock(): void
    {
        $this->assertEquals(false, PaymentSettlementService::isMockReference(''));
    }
}
