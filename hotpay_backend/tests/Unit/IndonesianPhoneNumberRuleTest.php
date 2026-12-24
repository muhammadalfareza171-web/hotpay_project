<?php

namespace Tests\Unit;

use App\Rules\IndonesianPhoneNumber;
use PHPUnit\Framework\TestCase;

/**
 * Unit Test #2 - App\Rules\IndonesianPhoneNumber (validasi nomor WhatsApp).
 * Jalankan: php artisan test --filter=IndonesianPhoneNumberRuleTest
 */
class IndonesianPhoneNumberRuleTest extends TestCase
{
    /** Menjalankan rule dan mengembalikan pesan gagal (null bila lolos). */
    private function check(string $value): ?string
    {
        $message = null;
        (new IndonesianPhoneNumber())->validate('phone', $value, function (string $msg) use (&$message) {
            $message = $msg;
        });

        return $message;
    }

    public function test_nomor_08_yang_valid_lolos(): void
    {
        $this->assertNull($this->check('081234567890'));
    }

    public function test_nomor_628_dan_8_yang_valid_lolos(): void
    {
        $this->assertNull($this->check('6281234567890'));
        $this->assertNull($this->check('81234567890'));
    }

    public function test_nomor_terlalu_pendek_ditolak(): void
    {
        $message = $this->check('0812345');

        $this->assertNotNull($message);
        $this->assertEquals('Nomor WhatsApp / HP tidak valid.', $message);
    }

    public function test_nomor_terlalu_panjang_ditolak(): void
    {
        $this->assertNotNull($this->check('0812345678901234567'));
    }

    public function test_awalan_salah_ditolak_dengan_pesan_awalan(): void
    {
        $message = $this->check('071234567890');

        $this->assertNotNull($message);
        $this->assertEquals('Nomor WhatsApp harus berawalan 08, 628, atau 8.', $message);
    }

    public function test_input_tanpa_angka_ditolak(): void
    {
        $this->assertTrue($this->check('abcdefghij') !== null);
    }
}
