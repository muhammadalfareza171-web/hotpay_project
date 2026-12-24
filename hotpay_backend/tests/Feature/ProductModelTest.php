<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Product;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Feature Test - Model utama: Product (CRUD Test dengan database).
 * Jalankan: php artisan test --filter=ProductModelTest
 */
class ProductModelTest extends TestCase
{
    use RefreshDatabase;

    private function buatProduk(array $override = []): Product
    {
        return Product::create(array_merge([
            'product_name' => 'Mie Tarempa Ori',
            'category' => 'Makanan Berat',
            'price' => 18000,
            'is_active' => true,
        ], $override));
    }

    public function test_dapat_membuat_produk_baru(): void
    {
        $produk = $this->buatProduk();

        $this->assertDatabaseHas('products', [
            'product_name' => 'Mie Tarempa Ori',
            'category' => 'Makanan Berat',
        ]);
        $this->assertNotNull($produk->product_id);
    }

    public function test_dapat_mengambil_produk_berdasarkan_id(): void
    {
        $produk = $this->buatProduk(['product_name' => 'Luti Gendang']);

        $ditemukan = Product::find($produk->product_id);

        $this->assertNotNull($ditemukan);
        $this->assertEquals('Luti Gendang', $ditemukan->product_name);
        $this->assertEquals($produk->product_id, $ditemukan->product_id);
    }

    public function test_dapat_update_produk(): void
    {
        $produk = $this->buatProduk();

        $produk->update(['product_name' => 'Mie Tarempa Seafood', 'price' => 22000]);

        $this->assertDatabaseHas('products', [
            'product_id' => $produk->product_id,
            'product_name' => 'Mie Tarempa Seafood',
        ]);
        $this->assertDatabaseMissing('products', ['product_name' => 'Mie Tarempa Ori']);
    }

    public function test_dapat_delete_produk(): void
    {
        $produk = $this->buatProduk();
        $id = $produk->product_id;

        $produk->delete();

        $this->assertDatabaseMissing('products', ['product_id' => $id]);
        $this->assertNull(Product::find($id));
    }

    public function test_jumlah_produk_di_database_sesuai(): void
    {
        $this->assertDatabaseCount('products', 0);

        $this->buatProduk(['product_name' => 'Produk 1']);
        $this->buatProduk(['product_name' => 'Produk 2']);
        $this->buatProduk(['product_name' => 'Produk 3']);

        $this->assertDatabaseCount('products', 3);
        $this->assertCount(3, Product::all());
    }

    public function test_cast_is_active_menjadi_boolean_dan_harga_dua_desimal(): void
    {
        $produk = $this->buatProduk(['is_active' => 1, 'price' => 18000])->fresh();

        $this->assertTrue($produk->is_active);
        $this->assertEquals('18000.00', $produk->price);

        $produk->update(['is_active' => 0]);
        $this->assertFalse($produk->fresh()->is_active);
    }

    public function test_relasi_produk_memiliki_banyak_slot_mesin(): void
    {
        $mesin = Machine::create(['machine_code' => 'HP-M1', 'machine_name' => 'Kios Model', 'location' => 'Gedung A', 'status' => 'online', 'created_at' => now()]);
        $produk = $this->buatProduk();
        foreach (['A1', 'A2'] as $kode) {
            MachineSlot::create([
                'machine_id' => $mesin->machine_id, 'product_id' => $produk->product_id, 'slot_code' => $kode,
                'stock_qty' => 5, 'max_capacity' => 12, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true,
            ]);
        }

        $this->assertCount(2, $produk->slots);
        $this->assertDatabaseCount('machine_slots', 2);
    }
}
