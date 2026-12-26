<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Payment;
use App\Models\Product;
use App\Models\Transaction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

/**
 * Pembuatan QRIS saat checkout.
 * Menjalankan: php artisan test --filter=MidtransQrisTest
 */
class MidtransQrisTest extends TestCase
{
    use RefreshDatabase;

    private const QR_STRING = '00020101021226570011ID.CO.QRIS.WWW0118936009150000000000020800000000303UMI51440014ID.CO.QRIS.WWW0215ID10200000000000303UMI5204581253033605802ID5910HOTPAY TEST6005BATAM61051234562070703A0163044ABC';

    protected function setUp(): void
    {
        parent::setUp();

        config([
            'midtrans.server_key' => 'SB-Mid-server-TESTKEY',
            'midtrans.allow_simulation' => false,
            'midtrans.mock_fallback' => false,
        ]);
    }

    /** @return array{0: User, 1: Product} */
    private function userAndProduct(): array
    {
        $machine = Machine::create(['machine_code' => 'HP-TEST', 'machine_name' => 'Kios Test', 'location' => 'Batam', 'status' => 'online', 'created_at' => now()]);
        $product = Product::create(['product_name' => 'Mie Sagu', 'category' => 'Makanan Berat', 'price' => 18000, 'is_active' => true]);
        MachineSlot::create(['machine_id' => $machine->machine_id, 'product_id' => $product->product_id, 'slot_code' => 'A1', 'stock_qty' => 10, 'max_capacity' => 12, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true]);

        $user = User::create([
            'full_name' => 'Pelanggan Uji', 'email' => 'uji@example.com', 'phone' => '6281200001111',
            'password_hash' => Hash::make('rahasia123'), 'role' => 'customer', 'is_active' => true, 'is_verified' => true,
        ]);

        return [$user, $product];
    }

    private function checkout(User $user, Product $product)
    {
        return $this->actingAs($user, 'sanctum')->postJson('/api/transactions', [
            'items' => [['product_id' => $product->product_id, 'quantity' => 1]],
        ]);
    }

    public function test_checkout_prefers_the_v2_qr_image_and_returns_the_qr_string(): void
    {
        Http::fake(['api.sandbox.midtrans.com/*' => Http::response([
            'transaction_id' => 'mid-v2',
            'transaction_status' => 'pending',
            'qr_string' => self::QR_STRING,
            'actions' => [
                ['name' => 'generate-qr-code', 'method' => 'GET', 'url' => 'https://api.sandbox.midtrans.com/v2/qris/mid-v2/qr-code'],
                ['name' => 'generate-qr-code-v2', 'method' => 'GET', 'url' => 'https://api.sandbox.midtrans.com/v4/qris/mid-v2/qr-code'],
            ],
        ], 201)]);

        [$user, $product] = $this->userAndProduct();

        $this->checkout($user, $product)->assertCreated()
            ->assertJsonPath('data.payment.qr_code_url', 'https://api.sandbox.midtrans.com/v4/qris/mid-v2/qr-code')
            ->assertJsonPath('data.payment.qr_string', self::QR_STRING)
            ->assertJsonPath('data.payment.is_simulated', false);
    }

    public function test_qr_string_is_never_sent_to_a_third_party_when_midtrans_gives_no_image_url(): void
    {
        Http::fake(['api.sandbox.midtrans.com/*' => Http::response([
            'transaction_id' => 'mid-noimg',
            'transaction_status' => 'pending',
            'qr_string' => self::QR_STRING,
        ], 201)]);

        [$user, $product] = $this->userAndProduct();

        $this->checkout($user, $product)->assertCreated()
            ->assertJsonPath('data.payment.qr_code_url', null)
            ->assertJsonPath('data.payment.qr_string', self::QR_STRING);

        Http::assertNotSent(fn ($r) => str_contains($r->url(), 'qrserver.com'));
    }

    public function test_midtrans_rejection_is_reported_and_not_replaced_by_a_fake_qr(): void
    {
        Http::fake(['api.sandbox.midtrans.com/*' => Http::response(['error' => 'Unauthorized'], 401)]);

        [$user, $product] = $this->userAndProduct();

        $this->checkout($user, $product)->assertStatus(502)
            ->assertJsonPath('message', fn ($m) => str_contains($m, 'Unauthorized')); // terlihat saat non-production

        $this->assertSame(0, Payment::where('gateway_reference', 'like', 'MIDTRANS-MOCK-%')->count());
        $this->assertSame('failed', Transaction::first()->status);
    }

    public function test_mock_qr_on_midtrans_failure_is_opt_in(): void
    {
        config(['midtrans.mock_fallback' => true]);
        Http::fake(['api.sandbox.midtrans.com/*' => Http::response(['error' => 'Unauthorized'], 401)]);

        [$user, $product] = $this->userAndProduct();

        $this->checkout($user, $product)->assertCreated()
            ->assertJsonPath('data.payment.is_simulated', true);
    }
}
