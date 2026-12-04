<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Notification;
use App\Models\Product;
use App\Models\Transaction;
use App\Models\TransactionItem;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Menjalankan: php artisan test --filter=OperatorBackendTest
 * Mencakup KF08 (pengaman tray), KF10 (notifikasi), KF06 (pencarian pesanan), dan kontak WhatsApp.
 */
class OperatorBackendTest extends TestCase
{
    use RefreshDatabase;

    private function setupMachine(): array
    {
        $machine = Machine::create(['machine_code' => 'HP-OP', 'machine_name' => 'Kios Operator', 'location' => 'Gedung A', 'status' => 'online', 'created_at' => now()]);
        $sagu = Product::create(['product_name' => 'Mie Sagu', 'category' => 'Makanan Berat', 'price' => 18000, 'is_active' => true]);
        $roti = Product::create(['product_name' => 'Roti Lutik', 'category' => 'Makanan Berat', 'price' => 12000, 'is_active' => true]);
        $a1 = MachineSlot::create(['machine_id' => $machine->machine_id, 'product_id' => $sagu->product_id, 'slot_code' => 'A1', 'stock_qty' => 10, 'max_capacity' => 12, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true]);
        $a2 = MachineSlot::create(['machine_id' => $machine->machine_id, 'product_id' => $roti->product_id, 'slot_code' => 'A2', 'stock_qty' => 10, 'max_capacity' => 12, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true]);

        return [$machine, $sagu, $roti, $a1, $a2];
    }

    private function operator(): User
    {
        return User::factory()->operator()->create();
    }

    private function orderOn(Machine $machine, MachineSlot $slot, Product $product, string $status, ?User $customer = null): Transaction
    {
        $trx = Transaction::create([
            'order_code' => 'TRX-' . date('Ymd') . '-' . strtoupper(substr(md5(uniqid('', true)), 0, 6)),
            'machine_id' => $machine->machine_id,
            'user_id' => $customer?->user_id,
            'total_amount' => $product->price,
            'status' => $status,
            'expired_at' => now()->addMinutes(15),
            'paid_at' => in_array($status, ['paid', 'processing', 'completed'], true) ? now() : null,
        ]);
        TransactionItem::create([
            'transaction_id' => $trx->transaction_id,
            'product_id' => $product->product_id,
            'slot_id' => $slot->slot_id,
            'quantity' => 1,
            'unit_price' => $product->price,
            'subtotal' => $product->price,
        ]);

        return $trx;
    }

    // ------------------------------------------------------------ KF10

    public function test_low_stock_notification_is_created_updated_and_auto_resolved_on_restock(): void
    {
        [, , , $a1] = $this->setupMachine();
        $op = $this->operator();

        // Turun ke batas bawah -> "menipis".
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$a1->slot_id}/stock", ['stock_qty' => 3])->assertOk();
        $this->assertSame(1, Notification::where('user_id', $op->user_id)->where('type', 'low_stock')->where('is_read', false)->count());

        // Turun lagi -> tetap satu notifikasi (tidak dobel), angkanya diperbarui.
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$a1->slot_id}/stock", ['stock_qty' => 2])->assertOk();
        $this->assertSame(1, Notification::where('type', 'low_stock')->count());
        $this->assertStringContainsString('tersisa 2', Notification::where('type', 'low_stock')->first()->message);

        // Habis -> notifikasi "menipis" ditutup, muncul "habis".
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$a1->slot_id}/stock", ['stock_qty' => 0])->assertOk();
        $this->assertSame(0, Notification::where('type', 'low_stock')->where('is_read', false)->count());
        $this->assertSame(1, Notification::where('type', 'out_of_stock')->where('is_read', false)->count());

        // Restok -> semua peringatan slot ini ditutup otomatis.
        $this->actingAs($op, 'sanctum')->postJson('/api/operator/restock', ['slot_id' => $a1->slot_id, 'added_qty' => 8])->assertOk();
        $this->assertSame(0, Notification::where('slot_id', $a1->slot_id)->where('is_read', false)->count());
    }

    public function test_operator_login_receives_pending_notifications_for_currently_low_slots(): void
    {
        [, , , $a1] = $this->setupMachine();
        $a1->update(['stock_qty' => 1]);

        // Operator dibuat SETELAH stok menipis: tidak ada notifikasi tersimpan untuknya.
        $op = User::factory()->operator()->create(['phone' => '6281200009999', 'password_hash' => bcrypt('rahasia123')]);
        $this->assertSame(0, Notification::count());

        $this->postJson('/api/operator/login', ['phone' => '081200009999', 'password' => 'rahasia123'])
            ->assertOk()
            ->assertJsonPath('data.operator.unread_notifications_count', 1);

        // Login kedua tidak menggandakan.
        $this->postJson('/api/operator/login', ['phone' => '081200009999', 'password' => 'rahasia123'])->assertOk();
        $this->assertSame(1, Notification::where('user_id', $op->user_id)->count());
    }

    // ------------------------------------------------------------ KF08

    public function test_swap_is_blocked_while_a_paid_order_is_active_on_the_tray(): void
    {
        [$machine, $sagu, , $a1, $a2] = $this->setupMachine();
        $op = $this->operator();
        $this->orderOn($machine, $a1, $sagu, 'processing');

        $this->actingAs($op, 'sanctum')
            ->postJson('/api/operator/slots/swap', ['slot_a_id' => $a1->slot_id, 'slot_b_id' => $a2->slot_id])
            ->assertStatus(409);

        $this->assertSame($sagu->product_id, $a1->fresh()->product_id);
    }

    public function test_swap_works_when_no_active_order_and_expired_pending_does_not_block(): void
    {
        [$machine, $sagu, $roti, $a1, $a2] = $this->setupMachine();
        $op = $this->operator();

        $expired = $this->orderOn($machine, $a1, $sagu, 'pending');
        $expired->update(['expired_at' => now()->subMinute()]);
        $this->orderOn($machine, $a2, $roti, 'completed');

        $this->actingAs($op, 'sanctum')
            ->postJson('/api/operator/slots/swap', ['slot_a_id' => $a1->slot_id, 'slot_b_id' => $a2->slot_id])
            ->assertOk();

        $this->assertSame($roti->product_id, $a1->fresh()->product_id);
        $this->assertSame($sagu->product_id, $a2->fresh()->product_id);
    }

    public function test_cannot_delete_menu_with_active_order_and_restock_requires_menu_in_slot(): void
    {
        [$machine, $sagu, , $a1] = $this->setupMachine();
        $op = $this->operator();
        $this->orderOn($machine, $a1, $sagu, 'paid');

        $this->actingAs($op, 'sanctum')->deleteJson("/api/operator/product/{$sagu->product_id}")->assertStatus(409);
        $this->assertTrue((bool) $sagu->fresh()->is_active);

        $empty = MachineSlot::create(['machine_id' => $machine->machine_id, 'product_id' => null, 'slot_code' => 'B1', 'stock_qty' => 0, 'max_capacity' => 10, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true]);
        $this->actingAs($op, 'sanctum')->postJson('/api/operator/restock', ['slot_id' => $empty->slot_id, 'added_qty' => 2])->assertStatus(422);
    }

    // ------------------------------------------------------------ KF06

    public function test_operator_can_search_orders_by_customer_name_phone_and_menu(): void
    {
        [$machine, $sagu, $roti, $a1, $a2] = $this->setupMachine();
        $op = $this->operator();
        $budi = User::factory()->create(['full_name' => 'Budi Santoso', 'phone' => '6281277665544']);
        $this->orderOn($machine, $a1, $sagu, 'completed', $budi);
        $this->orderOn($machine, $a2, $roti, 'completed');

        $names = fn (string $q) => collect($this->actingAs($op, 'sanctum')->getJson('/api/operator/orders?q=' . urlencode($q))->assertOk()->json('data.orders'))->pluck('items.0.product')->all();

        $this->assertSame(['Mie Sagu'], $names('Budi'));
        $this->assertSame(['Mie Sagu'], $names('77665544'));
        $this->assertSame(['Roti Lutik'], $names('Roti'));

        $rows = $this->actingAs($op, 'sanctum')->getJson('/api/operator/orders')->assertOk()->json('data.orders');
        $this->assertCount(2, $rows);
        $this->assertContains('Tamu', collect($rows)->pluck('customer.name')->all());
    }

    // ------------------------------------------------------------ WhatsApp operator

    public function test_support_endpoint_gives_whatsapp_link_with_prefilled_message(): void
    {
        $this->setupMachine();
        User::factory()->operator()->create(['full_name' => 'Operator Satu', 'phone' => '081200000001']);

        $res = $this->getJson('/api/support?order=%23AB12CD&location=Gedung%20Utama')->assertOk();

        $res->assertJsonPath('data.whatsapp_number', '6281200000001');
        $url = $res->json('data.whatsapp_url');
        $this->assertStringStartsWith('https://wa.me/6281200000001?text=', $url);
        $this->assertStringContainsString('AB12CD', rawurldecode($url));
        $this->assertStringContainsString('Gedung Utama', rawurldecode($url));
        $res->assertJsonPath('data.operator_online', false); // belum ada aktivitas operator
    }

    public function test_operator_number_from_database_wins_over_env_and_env_is_only_a_fallback(): void
    {
        $this->setupMachine();
        config(['support.whatsapp' => '0811-2222-3333']);

        // Tanpa operator ber-nomor di database -> pakai cadangan dari .env.
        $this->getJson('/api/support')->assertOk()->assertJsonPath('data.whatsapp_number', '6281122223333');

        // Operator didaftarkan developer -> nomor DATABASE yang dipakai.
        User::factory()->operator()->create(['phone' => '6281299998888']);
        $this->getJson('/api/support')->assertOk()->assertJsonPath('data.whatsapp_number', '6281299998888');
    }

    public function test_most_recently_active_operator_is_chosen_and_online_flag_follows_activity(): void
    {
        $this->setupMachine();
        $first = User::factory()->operator()->create(['phone' => '081200000001']);
        $second = User::factory()->operator()->create(['phone' => '081200000002']);

        // Belum ada aktivitas: operator terdaftar paling awal.
        $this->getJson('/api/support')->assertOk()
            ->assertJsonPath('data.whatsapp_number', '6281200000001')
            ->assertJsonPath('data.operator_online', false);

        // Operator kedua baru memakai aplikasi -> dia yang dihubungi & status online.
        $token = $second->createToken('operator-app', ['operator']);
        $token->accessToken->forceFill(['last_used_at' => now()])->save();

        $this->getJson('/api/support')->assertOk()
            ->assertJsonPath('data.whatsapp_number', '6281200000002')
            ->assertJsonPath('data.operator_online', true);
    }
}
