<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Feature Test - Controller utama: produk/menu HotPay.
 *  - Operator\MenuController : GET all, POST create, PUT update, DELETE (auth:sanctum + role:operator)
 *  - Shared\ProductController: GET katalog publik dan GET detail by ID
 * Jalankan: php artisan test --filter=ProductApiTest
 */
class ProductApiTest extends TestCase
{
    use RefreshDatabase;

    private Machine $mesin;

    protected function setUp(): void
    {
        parent::setUp();

        $this->mesin = Machine::create(['machine_code' => 'HP-API', 'machine_name' => 'Kios API', 'location' => 'Gedung A', 'status' => 'online', 'created_at' => now()]);
    }

    private function slot(string $kode, ?Product $produk = null, int $stok = 0): MachineSlot
    {
        return MachineSlot::create([
            'machine_id' => $this->mesin->machine_id,
            'product_id' => $produk?->product_id,
            'slot_code' => $kode,
            'stock_qty' => $stok,
            'max_capacity' => 12,
            'low_stock_threshold' => 3,
            'temperature' => 85,
            'is_active' => true,
        ]);
    }

    private function produk(string $nama, int $harga = 18000, bool $aktif = true): Product
    {
        return Product::create(['product_name' => $nama, 'category' => 'Makanan Berat', 'price' => $harga, 'is_active' => $aktif]);
    }

    private function operator(): User
    {
        return User::factory()->operator()->create();
    }

    // ---------------------------------------------------------- 200 GET ALL

    public function test_operator_dapat_mengambil_semua_menu_200(): void
    {
        foreach (['Mie Sagu', 'Roti Lutik', 'Mie Tarempa'] as $i => $nama) {
            $this->slot('A' . ($i + 1), $this->produk($nama), 5);
        }

        $response = $this->actingAs($this->operator(), 'sanctum')->getJson('/api/operator/products');

        $response->assertStatus(200)
            ->assertOk()
            ->assertJsonCount(3, 'data')
            ->assertJson(['status' => 'success']);
    }

    public function test_katalog_publik_hanya_menampilkan_produk_aktif(): void
    {
        $this->slot('A1', $this->produk('Mie Sagu'), 5);
        $this->slot('A2', $this->produk('Menu Nonaktif', 10000, false), 5);

        $response = $this->getJson('/api/products');

        $response->assertOk()->assertJsonCount(1, 'data');
    }

    // ---------------------------------------------------------- GET detail by ID

    public function test_dapat_mengambil_detail_produk_berdasarkan_id(): void
    {
        $produk = $this->produk('Mie Sagu', 18000);
        $this->slot('A1', $produk, 5);

        $response = $this->getJson("/api/products/{$produk->product_id}");

        $response->assertStatus(200)
            ->assertJson(['data' => ['name' => 'Mie Sagu', 'price' => 18000, 'availablePortions' => 5]]);
    }

    // ---------------------------------------------------------- 201 POST create

    public function test_operator_dapat_membuat_menu_baru_201(): void
    {
        $slot = $this->slot('A1');

        $response = $this->actingAs($this->operator(), 'sanctum')->postJson('/api/operator/product/add', [
            'product_name' => 'Mie Tarempa Seafood',
            'category' => 'Makanan Berat',
            'price' => 22000,
            'slot_id' => $slot->slot_id,
            'prep_time_sec' => 180,
        ]);

        $response->assertCreated()
            ->assertJson(['status' => 'success', 'message' => 'Menu baru berhasil ditambahkan.']);
        $this->assertDatabaseHas('products', ['product_name' => 'Mie Tarempa Seafood']);
        $this->assertDatabaseHas('machine_slots', ['slot_id' => $slot->slot_id, 'stock_qty' => 0]);
        $this->assertDatabaseCount('products', 1);
    }

    // ---------------------------------------------------------- PUT update

    public function test_operator_dapat_mengubah_menu_200(): void
    {
        $produk = $this->produk('Mie Sagu', 18000);
        $this->slot('A1', $produk, 5);

        $response = $this->actingAs($this->operator(), 'sanctum')->putJson("/api/operator/product/update/{$produk->product_id}", [
            'product_name' => 'Mie Sagu Spesial',
            'price' => 20000,
        ]);

        $response->assertOk()->assertJson(['message' => 'Menu berhasil diperbarui.']);
        $this->assertDatabaseHas('products', ['product_id' => $produk->product_id, 'product_name' => 'Mie Sagu Spesial']);
        $this->assertDatabaseMissing('products', ['product_name' => 'Mie Sagu']);
    }

    // ---------------------------------------------------------- DELETE destroy

    public function test_operator_dapat_menghapus_menu_tanpa_riwayat_transaksi(): void
    {
        $produk = $this->produk('Menu Salah Input');
        $this->slot('A1', $produk, 0);

        $response = $this->actingAs($this->operator(), 'sanctum')->deleteJson("/api/operator/product/{$produk->product_id}");

        $response->assertOk()->assertJson(['data' => ['deleted' => true]]);
        $this->assertDatabaseMissing('products', ['product_id' => $produk->product_id]);
        $this->assertDatabaseHas('machine_slots', ['slot_code' => 'A1', 'product_id' => null]);
    }

    // ---------------------------------------------------------- validation error

    public function test_validasi_gagal_saat_nama_dan_harga_tidak_diisi_422(): void
    {
        $response = $this->actingAs($this->operator(), 'sanctum')->postJson('/api/operator/product/add', [
            'category' => 'Makanan Berat',
        ]);

        $response->assertStatus(422)
            ->assertJsonValidationErrors(['product_name', 'price', 'slot_id']);
        $this->assertDatabaseCount('products', 0);
    }

    public function test_validasi_gagal_saat_harga_nol_atau_negatif(): void
    {
        $slot = $this->slot('A1');

        $response = $this->actingAs($this->operator(), 'sanctum')->postJson('/api/operator/product/add', [
            'product_name' => 'Menu Gratis',
            'price' => 0,
            'slot_id' => $slot->slot_id,
        ]);

        $response->assertStatus(422)->assertJsonValidationErrors(['price']);
    }

    // ---------------------------------------------------------- 404 Not Found

    public function test_detail_produk_tidak_ada_mengembalikan_404(): void
    {
        $response = $this->getJson('/api/products/9999');

        $response->assertNotFound()->assertJson(['message' => 'Makanan tidak ditemukan.']);
    }

    public function test_hapus_menu_yang_tidak_ada_mengembalikan_404(): void
    {
        $response = $this->actingAs($this->operator(), 'sanctum')->deleteJson('/api/operator/product/9999');

        $response->assertNotFound()->assertJson(['message' => 'Menu tidak ditemukan.']);
    }

    public function test_ubah_menu_yang_tidak_ada_mengembalikan_404(): void
    {
        $response = $this->actingAs($this->operator(), 'sanctum')->putJson('/api/operator/product/update/9999', [
            'product_name' => 'Tidak Ada',
            'price' => 10000,
        ]);

        $response->assertStatus(404);
    }

    // ---------------------------------------------------------- 401 Unauthorized

    public function test_tanpa_token_semua_endpoint_menu_operator_401(): void
    {
        $this->getJson('/api/operator/products')->assertStatus(401);
        $this->postJson('/api/operator/product/add', [])->assertStatus(401);
        $this->putJson('/api/operator/product/update/1', [])->assertStatus(401);
        $this->deleteJson('/api/operator/product/1')->assertStatus(401);
    }

    public function test_token_pelanggan_ditolak_403_pada_endpoint_operator(): void
    {
        /** @var User $pelanggan */ $pelanggan = User::factory()->create();

        $this->actingAs($pelanggan, 'sanctum')->getJson('/api/operator/products')->assertStatus(403);
    }
}
