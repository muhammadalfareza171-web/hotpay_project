<?php

namespace Tests\Unit;

use App\Support\PhoneNumber;
use PHPUnit\Framework\TestCase;

/**
 * Unit Test #1 - App\Support\PhoneNumber (percabangan format nomor HP).
 * Jalankan: php artisan test --filter=PhoneNumberFormatTest
 */
class PhoneNumberFormatTest extends TestCase
{
    public function test_nomor_berawalan_nol_diubah_ke_62(): void
    {
        $result = PhoneNumber::normalize('081234567890');

        $this->assertEquals('6281234567890', $result);
    }

    public function test_nomor_berawalan_8_ditambah_62(): void
    {
        $this->assertEquals('6281234567890', PhoneNumber::normalize('81234567890'));
    }

    public function test_nomor_dengan_plus_dan_tanda_hubung_dibersihkan(): void
    {
        $this->assertEquals('6281234567890', PhoneNumber::normalize('+62 812-3456-7890'));
    }

    public function test_nomor_62_tidak_diubah_lagi(): void
    {
        $result = PhoneNumber::normalize('6281234567890');

        $this->assertTrue(str_starts_with($result, '62'));
        $this->assertEquals('6281234567890', $result);
    }

    public function test_variants_nomor_08_memuat_tiga_bentuk_unik(): void
    {
        // Bentuk asli "08..." sama dengan bentuk 08, sehingga duplikatnya dibuang.
        $variants = PhoneNumber::variants('081234567890');

        $this->assertCount(3, $variants);
        $this->assertContains('081234567890', $variants);
        $this->assertContains('6281234567890', $variants);
        $this->assertContains('+6281234567890', $variants);
        $this->assertFalse(count($variants) !== count(array_unique($variants)));
    }

    public function test_variants_nomor_tanpa_awalan_memuat_empat_bentuk(): void
    {
        $variants = PhoneNumber::variants('81234567890');

        $this->assertCount(4, $variants);
        $this->assertContains('81234567890', $variants);
    }
}
