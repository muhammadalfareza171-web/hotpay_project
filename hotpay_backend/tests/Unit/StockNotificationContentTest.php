<?php

namespace Tests\Unit;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Services\Operator\NotificationService;
use Tests\TestCase;

/**
 * Unit Test #5 - NotificationService::contentFor (percabangan stok aman / menipis / habis).
 * Tanpa database: slot, produk, dan mesin dibuat di memori (memakai Tests\TestCase karena service membaca config).
 * Jalankan: php artisan test --filter=StockNotificationContentTest
 */
class StockNotificationContentTest extends TestCase
{
    private function slot(int $stock, int $threshold = 3, bool $active = true, bool $withProduct = true): MachineSlot
    {
        $slot = new MachineSlot([
            'product_id' => $withProduct ? 1 : null,
            'slot_code' => 'A1',
            'stock_qty' => $stock,
            'max_capacity' => 12,
            'low_stock_threshold' => $threshold,
            'is_active' => $active,
        ]);
        $slot->setRelation('product', $withProduct ? new Product(['product_name' => 'Mie Sagu']) : null);
        $slot->setRelation('machine', new Machine(['machine_name' => 'Kios Gedung A']));

        return $slot;
    }

    public function test_stok_di_atas_ambang_tidak_menghasilkan_notifikasi(): void
    {
        $this->assertNull((new NotificationService())->contentFor($this->slot(10)));
    }

    public function test_stok_sama_dengan_ambang_menghasilkan_low_stock(): void
    {
        $content = (new NotificationService())->contentFor($this->slot(3));

        $this->assertNotNull($content);
        $this->assertEquals('low_stock', $content['type']);
        $this->assertEquals('Stok menipis: Mie Sagu', $content['title']);
    }

    public function test_stok_nol_menghasilkan_out_of_stock(): void
    {
        $content = (new NotificationService())->contentFor($this->slot(0));

        $this->assertEquals('out_of_stock', $content['type']);
        $this->assertStringContainsString('kehabisan stok (0/12 porsi)', $content['message']);
    }

    public function test_slot_nonaktif_atau_tanpa_produk_tidak_menghasilkan_notifikasi(): void
    {
        $service = new NotificationService();

        $this->assertNull($service->contentFor($this->slot(0, 3, false)));
        $this->assertNull($service->contentFor($this->slot(0, 3, true, false)));
    }

    public function test_daftar_jenis_notifikasi_hanya_dua(): void
    {
        $this->assertCount(2, NotificationService::TYPES);
        $this->assertContains('low_stock', NotificationService::TYPES);
        $this->assertContains('out_of_stock', NotificationService::TYPES);
    }
}
