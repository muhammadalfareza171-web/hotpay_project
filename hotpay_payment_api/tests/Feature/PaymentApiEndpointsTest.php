<?php

namespace Tests\Feature;

use App\Models\AuditLog;
use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Payment;
use App\Models\Product;
use App\Models\Transaction;
use App\Models\User;
use App\Services\Payment\PaymentSettlementService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

/**
 * Pengujian lengkap endpoint HotPay Payment API:
 * health, checkout (customer & guest), payment detail/sync, Snap, webhook settlement,
 * refund issue, dan monitoring operator.
 */
class PaymentApiEndpointsTest extends TestCase
{
    use RefreshDatabase;

    private const SERVER_KEY = 'SB-Mid-server-TESTKEY';

    protected function setUp(): void
    {
        parent::setUp();

        config([
            'midtrans.server_key' => self::SERVER_KEY,
            'midtrans.client_key' => 'SB-Mid-client-TESTKEY',
            'midtrans.signature_key' => '',
            'midtrans.mock_fallback' => false,
            'hardware.trigger_url' => null,
            'fonnte.token' => '',
        ]);
    }

    /** @return array{customer: User, operator: User, product: Product, slot: MachineSlot} */
    private function seedFixtures(): array
    {
        $machine = Machine::create([
            'machine_code' => 'HP-PAY',
            'machine_name' => 'Kios Payment Test',
            'location' => 'Batam',
            'status' => 'online',
            'created_at' => now(),
        ]);

        $product = Product::create([
            'product_name' => 'Nasi Goreng Panas',
            'category' => 'Makanan Berat',
            'price' => 20000,
            'is_active' => true,
        ]);

        $slot = MachineSlot::create([
            'machine_id' => $machine->machine_id,
            'product_id' => $product->product_id,
            'slot_code' => 'A1',
            'stock_qty' => 10,
            'max_capacity' => 12,
            'low_stock_threshold' => 2,
            'temperature' => 85,
            'is_active' => true,
        ]);

        $customer = User::create([
            'full_name' => 'Pelanggan Bayar',
            'email' => 'customer@pay.test',
            'phone' => '6281200002222',
            'password_hash' => Hash::make('secret123'),
            'role' => User::ROLE_CUSTOMER,
            'is_active' => true,
            'is_verified' => true,
        ]);

        $operator = User::create([
            'full_name' => 'Operator Bayar',
            'email' => 'operator@pay.test',
            'phone' => '6281200008888',
            'password_hash' => Hash::make('secret123'),
            'role' => User::ROLE_OPERATOR,
            'is_active' => true,
            'is_verified' => true,
        ]);

        return compact('customer', 'operator', 'product', 'slot');
    }

    private function signCallback(string $orderCode, string $statusCode, string $grossAmount): string
    {
        return hash('sha512', $orderCode . $statusCode . $grossAmount . self::SERVER_KEY);
    }

    public function test_health_endpoint_reports_payment_environment(): void
    {
        $this->getJson('/api/health')
            ->assertOk()
            ->assertJson([
                'service' => 'HotPay Payment API',
                'status' => 'healthy',
                'payment_environment' => 'sandbox',
                'midtrans_configured' => true,
            ]);
    }

    public function test_guest_checkout_detail_and_sync_flow(): void
    {
        $fixtures = $this->seedFixtures();

        Http::fake([
            'api.sandbox.midtrans.com/v2/charge' => Http::response([
                'status_code' => '201',
                'transaction_id' => 'mid-guest-1',
                'transaction_status' => 'pending',
                'qr_string' => '000201010212MOCKQR',
                'actions' => [
                    ['name' => 'generate-qr-code-v2', 'url' => 'https://api.sandbox.midtrans.com/v4/qris/mid-guest-1/qr-code'],
                ],
            ], 201),
            'api.sandbox.midtrans.com/v2/*/status' => Http::response([
                'status_code' => '200',
                'transaction_id' => 'mid-guest-1',
                'transaction_status' => 'settlement',
                'gross_amount' => '20000.00',
                'fraud_status' => 'accept',
            ], 200),
        ]);

        $checkout = $this->postJson('/api/transactions', [
            'items' => [['product_id' => $fixtures['product']->product_id, 'quantity' => 1]],
        ])->assertCreated();

        $orderCode = $checkout->json('data.order_code');
        $guestToken = $checkout->json('data.guest_token');

        $this->assertNotEmpty($guestToken);

        // Tanpa token tamu -> 404
        $this->getJson("/api/payments/{$orderCode}")->assertNotFound();

        // Dengan X-Guest-Token -> 200
        $this->withHeader('X-Guest-Token', $guestToken)
            ->getJson("/api/payments/{$orderCode}")
            ->assertOk()
            ->assertJsonPath('data.order_code', $orderCode)
            ->assertJsonPath('data.payment_status', 'pending')
            ->assertJsonPath('data.amount', 20000);

        // Sync ke Midtrans -> lunas & stok berkurang 1
        $this->withHeader('X-Guest-Token', $guestToken)
            ->postJson("/api/payments/{$orderCode}/sync")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'paid')
            ->assertJsonPath('data.synced_with_gateway', true);

        $this->assertSame(9, $fixtures['slot']->fresh()->stock_qty);
    }

    public function test_snap_token_creation_for_pending_order(): void
    {
        $fixtures = $this->seedFixtures();

        Http::fake([
            'api.sandbox.midtrans.com/v2/charge' => Http::response([
                'status_code' => '201',
                'transaction_id' => 'mid-snap-qris',
                'transaction_status' => 'pending',
                'qr_string' => 'QR-SNAP-TEST',
            ], 201),
            'app.sandbox.midtrans.com/snap/v1/transactions' => Http::response([
                'token' => 'snap-token-xyz',
                'redirect_url' => 'https://app.sandbox.midtrans.com/snap/v2/vtweb/snap-token-xyz',
            ], 201),
        ]);

        $checkout = $this->actingAs($fixtures['customer'], 'sanctum')
            ->postJson('/api/transactions', [
                'items' => [['product_id' => $fixtures['product']->product_id, 'quantity' => 1]],
            ])->assertCreated();

        $orderCode = $checkout->json('data.order_code');

        $this->actingAs($fixtures['customer'], 'sanctum')
            ->postJson('/api/payments/snap', ['order_code' => $orderCode])
            ->assertOk()
            ->assertJsonPath('data.snap_token', 'snap-token-xyz')
            ->assertJsonPath('data.redirect_url', 'https://app.sandbox.midtrans.com/snap/v2/vtweb/snap-token-xyz');
    }

    public function test_webhook_settles_order_and_operator_can_inspect_callbacks_and_issues(): void
    {
        $fixtures = $this->seedFixtures();

        Http::fake([
            'api.sandbox.midtrans.com/v2/charge' => Http::response([
                'status_code' => '201',
                'transaction_id' => 'mid-cb-1',
                'transaction_status' => 'pending',
                'qr_string' => 'QR-CB-TEST',
            ], 201),
        ]);

        $checkout = $this->actingAs($fixtures['customer'], 'sanctum')
            ->postJson('/api/transactions', [
                'items' => [['product_id' => $fixtures['product']->product_id, 'quantity' => 1]],
            ])->assertCreated();

        $orderCode = $checkout->json('data.order_code');

        // 1. Callback nominal salah -> 422 & tercatat sebagai amount_mismatch
        $this->postJson('/api/midtrans/notification', [
            'order_id' => $orderCode,
            'status_code' => '200',
            'gross_amount' => '1000.00',
            'transaction_status' => 'settlement',
            'transaction_id' => 'mid-cb-wrong',
            'signature_key' => $this->signCallback($orderCode, '200', '1000.00'),
        ])->assertStatus(422);

        // 2. Callback valid -> 200 & order lunas
        $this->postJson('/api/payments/callback', [
            'order_id' => $orderCode,
            'status_code' => '200',
            'gross_amount' => '20000.00',
            'transaction_status' => 'settlement',
            'transaction_id' => 'mid-cb-ok',
            'signature_key' => $this->signCallback($orderCode, '200', '20000.00'),
        ])->assertOk();

        $this->assertSame('paid', Payment::whereHas('transaction', fn ($q) => $q->where('order_code', $orderCode))->first()->status);

        // Customer ditolak akses endpoint operator (403)
        $this->actingAs($fixtures['customer'], 'sanctum')
            ->getJson('/api/operator/payments')
            ->assertForbidden();

        // Operator bisa melihat daftar, detail, callback, dan issues
        $this->actingAs($fixtures['operator'], 'sanctum')
            ->getJson('/api/operator/payments')
            ->assertOk()
            ->assertJsonPath('data.summary.paid_count', 1)
            ->assertJsonPath('data.summary.paid_amount', 20000);

        $this->actingAs($fixtures['operator'], 'sanctum')
            ->getJson("/api/operator/payments/{$orderCode}")
            ->assertOk()
            ->assertJsonPath('data.order_code', $orderCode);

        $this->actingAs($fixtures['operator'], 'sanctum')
            ->getJson("/api/payments/{$orderCode}/callbacks")
            ->assertOk()
            ->assertJsonPath('data.count', 2);

        $this->actingAs($fixtures['operator'], 'sanctum')
            ->getJson('/api/operator/payments/issues')
            ->assertOk()
            ->assertJsonPath('data.count', 1)
            ->assertJsonPath('data.issues.0.type', 'amount_mismatch');
    }

    public function test_settlement_for_cancelled_order_logs_refund_issue_without_reviving(): void
    {
        $fixtures = $this->seedFixtures();

        $trx = Transaction::create([
            'order_code' => 'TRX-CANCEL-001',
            'machine_id' => $fixtures['slot']->machine_id,
            'user_id' => $fixtures['customer']->user_id,
            'total_amount' => 20000,
            'status' => 'cancelled',
            'expired_at' => now()->addMinutes(15),
        ]);

        Payment::create([
            'transaction_id' => $trx->transaction_id,
            'gateway_name' => 'Midtrans',
            'gateway_reference' => 'TRX-CANCEL-001',
            'payment_method' => 'QRIS',
            'environment' => 'sandbox',
            'amount' => 20000,
            'status' => 'cancelled',
        ]);

        $settled = app(PaymentSettlementService::class)->settle($trx, 'mid-late-paid');

        $this->assertFalse($settled);
        $this->assertSame('cancelled', $trx->fresh()->status);
        $this->assertSame(1, AuditLog::where('action', PaymentSettlementService::ISSUE_ACTION)->count());

        $this->actingAs($fixtures['operator'], 'sanctum')
            ->getJson('/api/operator/payments/issues')
            ->assertOk()
            ->assertJsonPath('data.issues.0.type', 'needs_refund')
            ->assertJsonPath('data.issues.0.order_code', 'TRX-CANCEL-001');
    }
}
