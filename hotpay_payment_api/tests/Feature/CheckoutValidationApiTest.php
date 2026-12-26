<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Feature Test - Controller tambahan #3: Customer\OrderController::validateCheckout
 * (validasi pesanan pelanggan sebelum pembayaran, boleh sebagai tamu).
 * Jalankan: php artisan test --filter=CheckoutValidationApiTest
 */
class CheckoutValidationApiTest extends TestCase
{
    use RefreshDatabase;

    private Machine $mesin;
    private Product $sagu;

    protected function setUp(): void
    {
        parent::setUp();

        $this->mesin = Machine::create(['machine_code' => 'HP-CO', 'machine_name' => 'Kios Checkout', 'location' => 'Gedung A', 'status' => 'online', 'created_at' => now()]);
        $this->sagu = Product::create(['product_name' => 'Mie Sagu', 'category' => 'Makanan Berat', 'price' => 18000, 'is_active' => true]);
        MachineSlot::create([
            'machine_id' => $this->mesin->machine_id, 'product_id' => $this->sagu->product_id, 'slot_code' => 'A1',
            'stock_qty' => 5, 'max_capacity' => 12, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true,
        ]);
    }

    private function body(int $productId, int $qty): array
    {
        return ['machine_id' => $this->mesin->machine_id, 'items' => [['product_id' => $productId, 'quantity' => $qty]]];
    }

    public function test_pesanan_valid_menghitung_total_harga_200(): void
    {
        $response = $this->postJson('/api/transactions/validate', $this->body($this->sagu->product_id, 2));

        $response->assertStatus(200)
            ->assertOk()
            ->assertJsonCount(1, 'data.items')
            ->assertJson(['data' => ['valid' => true, 'total_amount' => 36000]]);
        $this->assertDatabaseCount('transactions', 0); // validasi saja, belum membuat transaksi
    }

    public function test_pelanggan_login_juga_dapat_memvalidasi_pesanan(): void
    {
             /** @var User $pelanggan */
        $pelanggan = User::factory()->create();
    
        $response = $this->actingAs($pelanggan, 'sanctum')->postJson('/api/transactions/validate', $this->body($this->sagu->product_id, 1));

        $response->assertOk()->assertJson(['data' => ['total_amount' => 18000]]);
    }

    public function test_daftar_item_kosong_gagal_validasi_422(): void
    {
        $response = $this->postJson('/api/transactions/validate', ['machine_id' => $this->mesin->machine_id, 'items' => []]);

        $response->assertStatus(422)->assertJsonValidationErrors(['items']);
    }

    public function test_jumlah_pesanan_lebih_dari_10_gagal_validasi(): void
    {
        $response = $this->postJson('/api/transactions/validate', $this->body($this->sagu->product_id, 11));

        $response->assertStatus(422)->assertJsonValidationErrors(['items.0.quantity']);
    }

    public function test_stok_tidak_mencukupi_ditolak_422(): void
    {
        $response = $this->postJson('/api/transactions/validate', $this->body($this->sagu->product_id, 6));

        $response->assertStatus(422)->assertJson(['message' => 'Stok Mie Sagu tidak mencukupi (tersedia 5, diminta 6).']);
    }

    public function test_produk_tidak_ada_mengembalikan_404(): void
    {
        $response = $this->postJson('/api/transactions/validate', $this->body(9999, 1));

        $response->assertNotFound()->assertJson(['message' => 'Produk #9999 tidak tersedia.']);
    }

    public function test_token_operator_ditolak_403_pada_checkout_pelanggan(): void
    {
        $operator = User::factory()->operator()->create();

        $this->actingAs($operator, 'sanctum')
            ->postJson('/api/transactions/validate', $this->body($this->sagu->product_id, 1))
            ->assertStatus(403);
    }
}
