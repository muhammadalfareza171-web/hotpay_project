<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Feature Test - Controller tambahan #1: Operator\InventoryController (stok & restok slot mesin).
 * Jalankan: php artisan test --filter=InventoryApiTest
 */
class InventoryApiTest extends TestCase
{
    use RefreshDatabase;

    private MachineSlot $slot;

    protected function setUp(): void
    {
        parent::setUp();

        $mesin = Machine::create(['machine_code' => 'HP-INV', 'machine_name' => 'Kios Stok', 'location' => 'Gedung A', 'status' => 'online', 'created_at' => now()]);
        $produk = Product::create(['product_name' => 'Mie Sagu', 'category' => 'Makanan Berat', 'price' => 18000, 'is_active' => true]);
        $this->slot = MachineSlot::create([
            'machine_id' => $mesin->machine_id, 'product_id' => $produk->product_id, 'slot_code' => 'A1',
            'stock_qty' => 5, 'max_capacity' => 12, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true,
        ]);
    }

    private function operator(): User
    {
        return User::factory()->operator()->create();
    }

    public function test_operator_dapat_melihat_daftar_slot_200(): void
    {
        $response = $this->actingAs($this->operator(), 'sanctum')->getJson('/api/operator/slots');

        $response->assertStatus(200)->assertOk();
    }

    public function test_restok_menambah_stok_dan_mencatat_pergerakan_stok(): void
    {
        $response = $this->actingAs($this->operator(), 'sanctum')->postJson('/api/operator/restock', [
            'slot_id' => $this->slot->slot_id,
            'added_qty' => 4,
        ]);

        $response->assertOk();
        $this->assertDatabaseHas('machine_slots', ['slot_id' => $this->slot->slot_id, 'stock_qty' => 9]);
        $this->assertDatabaseHas('stock_movements', [
            'slot_id' => $this->slot->slot_id, 'movement_type' => 'restock', 'qty_change' => 4,
            'stock_before' => 5, 'stock_after' => 9,
        ]);
        $this->assertDatabaseCount('stock_movements', 1);
    }

    public function test_ubah_stok_langsung_berhasil_dalam_kapasitas(): void
    {
        $response = $this->actingAs($this->operator(), 'sanctum')
            ->putJson("/api/operator/slots/{$this->slot->slot_id}/stock", ['stock_qty' => 2]);

        $response->assertOk()->assertJson(['data' => ['slot_code' => 'A1', 'stock_qty' => 2]]);
        $this->assertDatabaseHas('machine_slots', ['slot_id' => $this->slot->slot_id, 'stock_qty' => 2]);
    }

    public function test_stok_melebihi_kapasitas_ditolak_422(): void
    {
        $response = $this->actingAs($this->operator(), 'sanctum')
            ->putJson("/api/operator/slots/{$this->slot->slot_id}/stock", ['stock_qty' => 99]);

        $response->assertStatus(422)->assertJson(['message' => 'Jumlah stok harus antara 0 dan 12.']);
        $this->assertDatabaseHas('machine_slots', ['slot_id' => $this->slot->slot_id, 'stock_qty' => 5]);
    }

    public function test_restok_tanpa_jumlah_gagal_validasi(): void
    {
        $response = $this->actingAs($this->operator(), 'sanctum')
            ->postJson('/api/operator/restock', ['slot_id' => $this->slot->slot_id]);

        $response->assertStatus(422)->assertJsonValidationErrors(['added_qty']);
    }

    public function test_slot_yang_tidak_ada_mengembalikan_404(): void
    {
        $response = $this->actingAs($this->operator(), 'sanctum')
            ->putJson('/api/operator/slots/9999/stock', ['stock_qty' => 1]);

        $response->assertNotFound()->assertJson(['message' => 'Slot tidak ditemukan.']);
    }

    public function test_tanpa_token_endpoint_stok_401_dan_token_pelanggan_403(): void
    {
        $this->postJson('/api/operator/restock', ['slot_id' => $this->slot->slot_id, 'added_qty' => 1])->assertStatus(401);

        /** @var User $pelanggan */ $pelanggan = User::factory()->create();
        $this->actingAs($pelanggan, 'sanctum')->getJson('/api/operator/slots')->assertStatus(403);
        $this->assertDatabaseCount('stock_movements', 0);
    }
}
