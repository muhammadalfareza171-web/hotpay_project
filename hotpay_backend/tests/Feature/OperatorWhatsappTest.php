<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Notification;
use App\Models\Product;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

/**
 * php artisan test --filter=OperatorWhatsappTest
 * Peringatan stok ke WhatsApp operator: nomor SELALU dari database (akun didaftarkan developer).
 */
class OperatorWhatsappTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        config([
            'fonnte.token' => 'tes-token',
            'fonnte.operator_alerts.enabled' => true,
            'fonnte.operator_alerts.cooldown_minutes' => 0,
        ]);
        Http::fake(['api.fonnte.com/*' => Http::response(['status' => true])]);
    }

    private function slot(string $code = 'A1', int $stock = 10): MachineSlot
    {
        $machine = Machine::firstOrCreate(
            ['machine_code' => 'HP-WA'],
            ['machine_name' => 'Kios WA', 'location' => 'Gedung A', 'status' => 'online', 'created_at' => now()]
        );
        $product = Product::create(['product_name' => 'Mie Sagu ' . $code, 'category' => 'Makanan Berat', 'price' => 18000, 'is_active' => true]);

        return MachineSlot::create([
            'machine_id' => $machine->machine_id, 'product_id' => $product->product_id, 'slot_code' => $code,
            'stock_qty' => $stock, 'max_capacity' => 12, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true,
        ]);
    }

    private function operator(string $phone = '081234567890', array $extra = []): User
    {
        return User::factory()->operator()->create(['phone' => $phone, 'full_name' => 'Budi Santoso'] + $extra);
    }

    private function setStock(User $op, MachineSlot $slot, int $qty): void
    {
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$slot->slot_id}/stock", ['stock_qty' => $qty])->assertOk();
    }

    private function sentTo(string $target): \Illuminate\Support\Collection
    {
        return Http::recorded(fn (Request $r) => str_contains($r->url(), 'fonnte.com') && ($r['target'] ?? null) === $target)
            ->map(fn ($pair) => (string) $pair[0]['message']);
    }

    public function test_low_then_out_of_stock_sends_whatsapp_to_database_number_once_per_state(): void
    {
        $slot = $this->slot();
        $op = $this->operator('081234567890'); // tersimpan 08xx, Fonnte menerima 62xx

        $this->setStock($op, $slot, 3);
        $messages = $this->sentTo('6281234567890');
        $this->assertCount(1, $messages);
        $this->assertStringContainsString('STOK MENIPIS', $messages[0]);
        $this->assertStringContainsString('Mie Sagu A1', $messages[0]);
        $this->assertStringContainsString('Halo Budi', $messages[0]);

        // Turun lagi (3 -> 2): notifikasi hanya diperbarui, tidak ada WhatsApp dobel.
        $this->setStock($op, $slot, 2);
        $this->assertCount(1, $this->sentTo('6281234567890'));

        // Habis: keadaan baru -> satu WhatsApp lagi.
        $this->setStock($op, $slot, 0);
        $messages = $this->sentTo('6281234567890');
        $this->assertCount(2, $messages);
        $this->assertStringContainsString('STOK HABIS', $messages[1]);
    }

    public function test_safe_stock_never_sends_whatsapp(): void
    {
        $slot = $this->slot();
        $op = $this->operator();

        $this->setStock($op, $slot, 8);

        Http::assertNothingSent();
    }

    public function test_only_active_operators_with_a_usable_number_receive_it(): void
    {
        $slot = $this->slot();
        $active = $this->operator('081200000001');
        $this->operator('081200000002', ['is_active' => false]);
        $this->operator('12345');                       // nomor tidak masuk akal
        User::factory()->create(['phone' => '081200000009']); // pelanggan

        $this->setStock($active, $slot, 2);

        $this->assertCount(1, $this->sentTo('6281200000001'));
        $this->assertCount(0, $this->sentTo('6281200000002'));
        $this->assertCount(0, $this->sentTo('6281200000009'));
        Http::assertSentCount(1);
    }

    public function test_every_active_operator_gets_the_alert(): void
    {
        $slot = $this->slot();
        $a = $this->operator('081200000011');
        $this->operator('081200000012');

        $this->setStock($a, $slot, 1);

        $this->assertCount(1, $this->sentTo('6281200000011'));
        $this->assertCount(1, $this->sentTo('6281200000012'));
    }

    public function test_cooldown_prevents_repeat_alert_for_same_slot_and_state(): void
    {
        config(['fonnte.operator_alerts.cooldown_minutes' => 120]);
        $slot = $this->slot();
        $op = $this->operator();

        $this->setStock($op, $slot, 3);                 // WA #1
        $this->actingAs($op, 'sanctum')->postJson('/api/operator/restock', ['slot_id' => $slot->slot_id, 'added_qty' => 8])->assertOk();
        $this->setStock($op, $slot, 3);                 // notifikasi baru, tapi masih dalam jeda

        $this->assertSame(2, Notification::where('type', 'low_stock')->count());
        $this->assertCount(1, $this->sentTo('6281234567890'));
    }

    public function test_switch_off_sends_nothing_but_in_app_notification_still_created(): void
    {
        config(['fonnte.operator_alerts.enabled' => false]);
        $slot = $this->slot();
        $op = $this->operator();

        $this->setStock($op, $slot, 2);

        Http::assertNothingSent();
        $this->assertSame(1, Notification::where('user_id', $op->user_id)->where('type', 'low_stock')->count());
    }

    public function test_whatsapp_failure_never_breaks_the_stock_update(): void
    {
        Http::fake(['api.fonnte.com/*' => Http::response(['status' => false, 'reason' => 'device disconnected'], 500)]);
        $slot = $this->slot();
        $op = $this->operator();

        $this->setStock($op, $slot, 2);

        $this->assertSame(2, $slot->fresh()->stock_qty);
        $this->assertSame(1, Notification::where('type', 'low_stock')->count());
    }

    public function test_operator_create_command_registers_phone_and_operator_can_login_and_gets_welcome(): void
    {
        $this->slot('A1', 2); // sudah menipis sebelum operator ada

        $this->artisan('operator:create', ['phone' => '+62 812-5555-0001', '--name' => 'Sari Dewi', '--password' => 'rahasia123'])
            ->assertSuccessful();

        $op = User::operators()->where('phone', '628125555001')->orWhere('phone', '6281255550001')->first();
        $this->assertNotNull($op);
        $this->assertSame('6281255550001', $op->phone);
        $this->assertTrue($op->is_active);

        // Login memakai nomor dalam bentuk apa pun.
        $this->postJson('/api/operator/login', ['phone' => '081255550001', 'password' => 'rahasia123'])->assertOk();

        // Notifikasi tertunda langsung ada + WhatsApp sambutan & rekap terkirim tanpa memuat kata sandi.
        $this->assertSame(1, Notification::where('user_id', $op->user_id)->where('type', 'low_stock')->count());
        $messages = $this->sentTo('6281255550001');
        $this->assertCount(2, $messages);
        $this->assertStringContainsString('AKUN OPERATOR HOTPAY', $messages[0]);
        $this->assertStringContainsString('REKAP STOK', $messages[1]);
        $this->assertStringNotContainsString('rahasia123', $messages->implode(' '));
    }

    public function test_operator_create_refuses_to_take_over_a_customer_number(): void
    {
        $customer = User::factory()->create(['phone' => '6281255550002']);

        $this->artisan('operator:create', ['phone' => '081255550002', '--password' => 'rahasia123'])->assertFailed();

        $this->assertSame('customer', $customer->fresh()->role);
    }

    public function test_operator_create_validates_phone_and_password(): void
    {
        $this->artisan('operator:create', ['phone' => '12345', '--password' => 'rahasia123'])->assertFailed();
        $this->artisan('operator:create', ['phone' => '081255550003', '--password' => 'pendek'])->assertFailed();

        $this->assertSame(0, User::operators()->count());
    }

    public function test_operator_create_is_idempotent_and_keeps_password_unless_reset(): void
    {
        $this->artisan('operator:create', ['phone' => '081255550004', '--name' => 'A', '--password' => 'rahasia123', '--no-wa' => true])->assertSuccessful();
        $this->artisan('operator:create', ['phone' => '081255550004', '--name' => 'Nama Baru', '--no-wa' => true])->assertSuccessful();

        $this->assertSame(1, User::operators()->count());
        $this->assertSame('Nama Baru', User::operators()->first()->full_name);
        $this->postJson('/api/operator/login', ['phone' => '081255550004', 'password' => 'rahasia123'])->assertOk();
        Http::assertNothingSent();
    }

    public function test_daily_digest_lists_problem_slots_only_for_active_operators(): void
    {
        $this->slot('A1', 2);
        $this->slot('A2', 0);
        $this->slot('A3', 9);
        $this->operator('081200000021');
        $this->operator('081200000022', ['is_active' => false]);

        $this->artisan('operator:stock-digest')->assertSuccessful();

        $messages = $this->sentTo('6281200000021');
        $this->assertCount(1, $messages);
        $this->assertStringContainsString('A1', $messages[0]);
        $this->assertStringContainsString('A2', $messages[0]);
        $this->assertStringContainsString('HABIS', $messages[0]);
        $this->assertStringNotContainsString('A3', $messages[0]);
        $this->assertCount(0, $this->sentTo('6281200000022'));
    }

    public function test_digest_is_silent_when_everything_is_fine(): void
    {
        $this->slot('A1', 9);
        $this->operator('081200000031');

        $this->artisan('operator:stock-digest')->assertSuccessful();

        Http::assertNothingSent();
    }

    public function test_operator_list_command_runs(): void
    {
        $this->operator('081200000041');

        $this->artisan('operator:list')->assertSuccessful();
    }
}
