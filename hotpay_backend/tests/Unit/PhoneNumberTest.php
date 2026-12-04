<?php

namespace Tests\Unit;

use App\Support\PhoneNumber;
use PHPUnit\Framework\TestCase;

class PhoneNumberTest extends TestCase
{
    public function test_normalize_converts_all_local_formats_to_62(): void
    {
        $this->assertSame('6281234567890', PhoneNumber::normalize('081234567890'));
        $this->assertSame('6281234567890', PhoneNumber::normalize('81234567890'));
        $this->assertSame('6281234567890', PhoneNumber::normalize('+62 812-3456-7890'));
        $this->assertSame('6281234567890', PhoneNumber::normalize('6281234567890'));
    }

    public function test_variants_cover_every_storage_format(): void
    {
        $variants = PhoneNumber::variants('081234567890');

        $this->assertContains('081234567890', $variants);
        $this->assertContains('6281234567890', $variants);
        $this->assertContains('+6281234567890', $variants);
        $this->assertSame($variants, array_values(array_unique($variants)));
    }
}
