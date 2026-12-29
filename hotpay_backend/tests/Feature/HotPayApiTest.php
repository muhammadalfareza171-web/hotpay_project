<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Otp;
use App\Models\Product;
use App\Models\Transaction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

/**
 * Menjalankan: php artisan test
 * Memakai SQLite in-memory (phpunit.xml) dan menyimulasikan Fonnte & Midtrans dengan Http::fake().
 */
class HotPayApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        config([
            'fonnte.token' => 'test-fonnte-token',
            'midtrans.server_key' => 'SB-Mid-server-TESTKEY',
            'hardware.api_key' => 'hw-test-key',
        ]);

        Http::fake([
            'api.fonnte.com/*' => Http::response(['status' => true], 200),
            'api.sandbox.midtrans.com/*' => Http::response([
                'transaction_id' => 'mid-123',
                'transaction_status' => 'pending',
                'qr_string' => '000201010212...',
                'actions' => [['name' => 'generate-qr-code', 'url' => 'https://example.test/qr.png']],
            ], 201),
        ]);
    }

    private function seedMachine(int $stock = 10): array
    {
        $machine = Machine::create(['machine_code' => 'HP-TEST', 'machine_name' => 'Kios Test', 'location' => 'Batam', 'status' => 'online', 'created_at' => now()]);
        $product = Product::create(['product_name' => 'Mie Sagu', 'category' => 'Makanan Berat', 'price' => 18000, 'is_active' => true]);
        $slot = MachineSlot::create(['machine_id' => $machine->machine_id, 'product_id' => $product->product_id, 'slot_code' => 'A1', 'stock_qty' => $stock, 'max_capacity' => 12, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true]);

        return [$machine, $product, $slot];
    }

    private function customer(array $attrs = []): User
    {
        return User::factory()->create($attrs);
    }

    // ---------------------------------------------------------------- AUTH

    public function test_register_creates_unverified_user_sends_otp_and_blocks_login_until_verified(): void
    {
        $this->postJson('/api/auth/register', [
            'name' => 'Budi Santoso', 'phone' => '081277665544', 'email' => 'budi@example.com', 'password' => 'rahasia123',
        ])->assertCreated()->assertJsonMissingPath('data.otp.debug_otp');

        $user = User::where('email', 'budi@example.com')->first();
        $this->assertFalse((bool) $user->is_verified);
        $this->assertSame('6281277665544', $user->phone);
        Http::assertSent(fn ($r) => str_contains($r->url(), 'fonnte.com'));

        $this->postJson('/api/auth/login', ['phone' => '081277665544', 'password' => 'rahasia123'])
            ->assertStatus(403)->assertJsonPath('errors.needs_verification', true);

        $code = Otp::where('phone', '6281277665544')->latest('otp_id')->value('otp_code');
        $this->assertSame(4, strlen($code));

        $this->postJson('/api/auth/otp/verify', ['phone' => '081277665544', 'otp_code' => $code, 'action' => 'register'])
            ->assertOk()->assertJsonStructure(['data' => ['token', 'user']]);

        $this->postJson('/api/auth/login', ['phone' => '081277665544', 'password' => 'rahasia123'])
            ->assertOk()->assertJsonStructure(['data' => ['token']]);
    }

    public function test_register_cannot_overwrite_a_verified_account(): void
    {
        $victim = $this->customer(['phone' => '6281200000001', 'email' => 'v@example.com']);
        $hash = $victim->password_hash;

        $this->postJson('/api/auth/register', [
            'name' => 'Penyerang', 'phone' => '081200000001', 'email' => 'attacker@example.com', 'password' => 'hacked123',
        ])->assertStatus(409);

        $this->assertSame($hash, $victim->fresh()->password_hash);
    }

    public function test_wrong_otp_is_rejected_and_locks_after_five_attempts(): void
    {
        $this->customer(['phone' => '6281200000002', 'is_verified' => false]);
        Otp::create(['phone' => '6281200000002', 'otp_code' => '4321', 'action' => 'register', 'status' => 'pending', 'attempts' => 0, 'expires_at' => now()->addMinutes(5)]);

        foreach (range(1, 5) as $i) {
            $this->postJson('/api/auth/otp/verify', ['phone' => '6281200000002', 'otp_code' => '0000', 'action' => 'register'])->assertStatus(422);
        }
        // Setelah 5x salah, OTP yang benar pun tidak berlaku lagi.
        $this->postJson('/api/auth/otp/verify', ['phone' => '6281200000002', 'otp_code' => '4321', 'action' => 'register'])->assertStatus(422);
    }

    public function test_otp_of_another_action_cannot_be_used_to_log_in(): void
    {
        $this->customer(['phone' => '6281200000003']);
        Otp::create(['phone' => '6281200000003', 'otp_code' => '5555', 'action' => 'reset_password', 'status' => 'pending', 'attempts' => 0, 'expires_at' => now()->addMinutes(5)]);

        $this->postJson('/api/auth/otp/verify', ['phone' => '6281200000003', 'otp_code' => '5555', 'action' => 'login'])->assertStatus(422);
        $this->postJson('/api/auth/otp/verify', ['phone' => '6281200000003', 'otp_code' => '5555', 'action' => 'reset_password'])->assertStatus(422); // aksi tidak diizinkan
    }

    public function test_failed_whatsapp_delivery_is_reported(): void
    {
        Http::swap(new \Illuminate\Http\Client\Factory());
        Http::fake(['api.fonnte.com/*' => Http::response(['status' => false, 'reason' => 'device disconnected'], 200)]);
        $this->customer(['phone' => '628120000004', 'is_verified' => false]);

        $this->postJson('/api/auth/otp/send', ['phone' => '08120000004', 'action' => 'register'])->assertStatus(502);
    }

    public function test_login_wrong_password_and_profile_requires_token(): void
    {
        $this->customer(['phone' => '6281200000005']);

        $this->postJson('/api/auth/login', ['phone' => '081200000005', 'password' => 'salah-banget'])->assertStatus(401);
        $this->getJson('/api/user/profile')->assertStatus(401);
    }

    public function test_reset_password_requires_matching_otp_and_revokes_tokens(): void
    {
        $user = $this->customer(['phone' => '6281200000006']);
        $user->createToken('old');
        Otp::create(['phone' => '6281200000006', 'otp_code' => '1111', 'action' => 'reset_password', 'status' => 'pending', 'attempts' => 0, 'expires_at' => now()->addMinutes(5)]);

        $this->postJson('/api/auth/reset-password', ['phone' => '081200000006', 'otp_code' => '1111', 'password' => 'baru12345', 'password_confirmation' => 'baru12345'])->assertOk();

        $this->assertTrue(Hash::check('baru12345', $user->fresh()->password_hash));
        $this->assertSame(0, $user->tokens()->count());
    }

    // ------------------------------------------------------------ CHECKOUT

    public function test_checkout_allows_guest_and_customer_uses_database_price_and_protects_history(): void
    {
        [, $product] = $this->seedMachine();
        $payload = ['items' => [['product_id' => $product->product_id, 'quantity' => 2, 'price' => 1]]];

        // KF12: Tamu bisa melakukan pembelian dasar tanpa login (dengan guest_token),
        // harga tetap dihitung dari database, tetapi riwayat/profil tetap wajib login.
        $guestRes = $this->postJson('/api/transactions', $payload)
            ->assertCreated()
            ->assertJsonPath('data.total_amount', 36000)
            ->assertJsonPath('data.is_guest', true)
            ->assertJsonPath('data.payment.qr_string', '000201010212...');

        $guestOrder = $guestRes->json('data.order_code');
        $guestToken = $guestRes->json('data.guest_token');
        $this->assertNotEmpty($guestToken);

        $this->getJson("/api/transactions/{$guestOrder}/process-status")->assertStatus(404);
        $this->getJson("/api/transactions/{$guestOrder}/process-status", ['X-Guest-Token' => $guestToken])
            ->assertOk()
            ->assertJsonPath('data.order_code', $guestOrder);

        $this->getJson('/api/orders/history')->assertStatus(401);

        $user = $this->customer();
        $this->actingAs($user, 'sanctum')->postJson('/api/transactions', $payload)
            ->assertCreated()
            ->assertJsonPath('data.total_amount', 36000)
            ->assertJsonPath('data.is_guest', false)
            ->assertJsonPath('data.payment.qr_string', '000201010212...');
    }

    public function test_checkout_rejects_more_than_available_stock_including_reservations(): void
    {
        [, $product] = $this->seedMachine(stock: 3);
        $a = $this->customer();
        $b = $this->customer();

        $this->actingAs($a, 'sanctum')->postJson('/api/transactions', ['items' => [['product_id' => $product->product_id, 'quantity' => 2]]])->assertCreated();
        // 2 porsi dicadangkan oleh pesanan A yang belum dibayar -> hanya 1 tersisa untuk B
        $this->actingAs($b, 'sanctum')->postJson('/api/transactions', ['items' => [['product_id' => $product->product_id, 'quantity' => 2]]])->assertStatus(422);
    }

    public function test_user_cannot_read_another_users_order_or_history(): void
    {
        [, $product] = $this->seedMachine();
        $owner = $this->customer();
        $other = $this->customer();

        $code = $this->actingAs($owner, 'sanctum')->postJson('/api/transactions', ['items' => [['product_id' => $product->product_id, 'quantity' => 1]]])
            ->json('data.order_code');

        $this->actingAs($other, 'sanctum')->getJson("/api/transactions/{$code}")->assertStatus(404);
        $this->actingAs($other, 'sanctum')->getJson("/api/transactions/{$code}/process-status")->assertStatus(404);
        // Riwayat pelanggan hanya menampilkan pesanan yang sudah dibayar.
        \App\Models\Transaction::where('order_code', $code)->update(['status' => 'paid', 'paid_at' => now()]);
        $this->actingAs($other, 'sanctum')->getJson('/api/orders/history')->assertOk()->assertJsonCount(0, 'data');
        $this->actingAs($owner, 'sanctum')->getJson('/api/orders/history')->assertOk()->assertJsonCount(1, 'data');
    }

    // ------------------------------------------------------------- WEBHOOK

    private function signed(string $orderCode, string $gross, string $status = 'settlement'): array
    {
        return [
            'order_id' => $orderCode,
            'status_code' => '200',
            'gross_amount' => $gross,
            'transaction_status' => $status,
            'transaction_id' => 'mid-123',
            'signature_key' => hash('sha512', $orderCode . '200' . $gross . 'SB-Mid-server-TESTKEY'),
        ];
    }

    public function test_webhook_rejects_bad_signature_and_wrong_amount(): void
    {
        [, $product] = $this->seedMachine();
        $user = $this->customer();
        $code = $this->actingAs($user, 'sanctum')->postJson('/api/transactions', ['items' => [['product_id' => $product->product_id, 'quantity' => 1]]])->json('data.order_code');

        $bad = $this->signed($code, '18000.00');
        $bad['signature_key'] = 'deadbeef';
        $this->postJson('/api/midtrans/notification', $bad)->assertStatus(403);

        $this->postJson('/api/midtrans/notification', $this->signed($code, '1.00'))->assertStatus(422);
        $this->assertSame('pending', Transaction::where('order_code', $code)->value('status'));
    }

    public function test_valid_webhook_settles_once_deducts_stock_and_starts_hardware(): void
    {
        [, $product, $slot] = $this->seedMachine(stock: 10);
        $user = $this->customer();
        $code = $this->actingAs($user, 'sanctum')->postJson('/api/transactions', ['items' => [['product_id' => $product->product_id, 'quantity' => 2]]])->json('data.order_code');

        $payload = $this->signed($code, '36000.00');
        $this->postJson('/api/midtrans/notification', $payload)->assertOk();
        $this->postJson('/api/midtrans/notification', $payload)->assertOk(); // webhook berulang

        $trx = Transaction::where('order_code', $code)->first();
        $this->assertSame('processing', $trx->status);
        $this->assertNotNull($trx->paid_at);
        $this->assertSame(8, $slot->fresh()->stock_qty); // dipotong sekali saja
        $this->assertSame('heating', $trx->process->status);
    }

    // ------------------------------------------------------------ OPERATOR

    public function test_operator_routes_are_forbidden_for_customers_and_guests(): void
    {
        $this->getJson('/api/dashboard/operator')->assertStatus(401);
        $this->actingAs($this->customer(), 'sanctum')->getJson('/api/operator/inventory')->assertStatus(403);
        $this->actingAs($this->customer(), 'sanctum')->postJson('/api/operator/restock', ['slot_id' => 1, 'added_qty' => 5])->assertStatus(403);
    }

    public function test_operator_login_has_no_default_password_and_restock_respects_capacity(): void
    {
        [, , $slot] = $this->seedMachine(stock: 10);
        $op = User::factory()->operator()->create(['phone' => '6282171577894']);

        $this->postJson('/api/operator/login', ['phone' => '082171577894', 'password' => '12345678'])->assertStatus(401);
        $this->postJson('/api/operator/login', ['phone' => '082171577894', 'password' => 'password123'])->assertOk()->assertJsonStructure(['data' => ['token']]);

        $this->actingAs($op, 'sanctum')->postJson('/api/operator/restock', ['slot_id' => $slot->slot_id, 'added_qty' => 5])->assertStatus(422);
        $this->actingAs($op, 'sanctum')->postJson('/api/operator/restock', ['slot_id' => $slot->slot_id, 'added_qty' => 2])->assertOk();
        $this->assertSame(12, $slot->fresh()->stock_qty);
    }

    // -------------------------------------------------------------- DEVICE

    public function test_device_endpoints_require_hardware_key(): void
    {
        $this->seedMachine();

        $this->getJson('/api/device/HP-TEST/slots')->assertStatus(401);
        $this->getJson('/api/device/HP-TEST/slots', ['X-Hardware-Key' => 'salah'])->assertStatus(401);
        $this->getJson('/api/device/HP-TEST/slots', ['X-Hardware-Key' => 'hw-test-key'])->assertOk();
    }

    public function test_midtrans_error_is_not_hidden_behind_mock_qr(): void
    {
        Http::swap(new \Illuminate\Http\Client\Factory());
        Http::fake([
            'api.sandbox.midtrans.com/*' => Http::response(['status_code' => '402', 'status_message' => 'Payment channel is not activated.'], 200),
        ]);

        $result = app(\App\Services\Payment\MidtransService::class)->createQrisTransaction('TRX-TEST-1', 18000);

        $this->assertFalse($result['success']);
        $this->assertStringContainsString('QRIS belum aktif', $result['message']);
    }

    public function test_environment_follows_server_key_prefix(): void
    {
        config(['midtrans.server_key' => 'Mid-server-PRODKEY']);
        Http::fake([
            'api.midtrans.com/*' => Http::response(['status_code' => '201', 'transaction_id' => 'p-1', 'transaction_status' => 'pending', 'qr_string' => '0002010102', 'actions' => [['name' => 'generate-qr-code-v2', 'url' => 'https://example.test/qr.png']]], 201),
        ]);

        $svc = app(\App\Services\Payment\MidtransService::class);
        $result = $svc->createQrisTransaction('TRX-TEST-2', 18000);

        $this->assertTrue($svc->isProduction());
        $this->assertTrue($result['success']);
        $this->assertSame('https://example.test/qr.png', $result['qr_code_url']);
        Http::assertSent(fn ($r) => str_starts_with($r->url(), 'https://api.midtrans.com/v2/charge'));
    }
}
