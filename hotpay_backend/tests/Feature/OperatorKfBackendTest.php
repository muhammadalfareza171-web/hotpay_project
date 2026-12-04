<?php

namespace Tests\Feature;

use App\Models\AuditLog;
use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Notification;
use App\Models\Product;
use App\Models\StockMovement;
use App\Models\Transaction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

/**
 * php artisan test --filter=OperatorKfBackendTest
 * Penyempurnaan backend KF04 (pembayaran), KF06 (monitoring/ekspor), KF07 (menu), KF08 (stok), KF10 (notifikasi).
 */
class OperatorKfBackendTest extends TestCase
{
    use RefreshDatabase;

    private const PNG = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

    private Machine $machine;
    private Product $sagu;
    private Product $roti;
    private MachineSlot $a1;
    private MachineSlot $a2;

    protected function setUp(): void
    {
        parent::setUp();

        config([
            'fonnte.token' => 'tes-token',
            'fonnte.operator_alerts.cooldown_minutes' => 0,
            'midtrans.server_key' => 'SB-Mid-server-TESTKEY',
        ]);
        Http::fake([
            'api.fonnte.com/*' => Http::response(['status' => true]),
            'api.sandbox.midtrans.com/*' => Http::response([
                'transaction_id' => 'mid-123', 'transaction_status' => 'pending', 'qr_string' => '000201...',
                'actions' => [['name' => 'generate-qr-code', 'url' => 'https://example.test/qr.png']],
            ], 201),
        ]);
        Storage::fake('public');

        $this->machine = Machine::create(['machine_code' => 'HP-KF', 'machine_name' => 'Kios KF', 'location' => 'Gedung A', 'status' => 'online', 'created_at' => now()]);
        $this->sagu = Product::create(['product_name' => 'Mie Sagu', 'category' => 'Makanan Berat', 'price' => 18000, 'is_active' => true]);
        $this->roti = Product::create(['product_name' => 'Roti Lutik', 'category' => 'Makanan Berat', 'price' => 12000, 'is_active' => true]);
        $this->a1 = $this->slot('A1', $this->sagu, 10);
        $this->a2 = $this->slot('A2', $this->roti, 10);
    }

    private function slot(string $code, ?Product $product, int $stock): MachineSlot
    {
        return MachineSlot::create([
            'machine_id' => $this->machine->machine_id, 'product_id' => $product?->product_id, 'slot_code' => $code,
            'stock_qty' => $stock, 'max_capacity' => 12, 'low_stock_threshold' => 3, 'temperature' => 85, 'is_active' => true,
        ]);
    }

    private function operator(): User
    {
        return User::factory()->operator()->create(['phone' => '6281299990001']);
    }

    private function checkout(Product $product, int $qty = 1): string
    {
        return $this->actingAs(User::factory()->create(), 'sanctum')
            ->postJson('/api/transactions', ['items' => [['product_id' => $product->product_id, 'quantity' => $qty]]])
            ->assertCreated()
            ->json('data.order_code');
    }

    private function signed(string $code, string $gross): array
    {
        return [
            'order_id' => $code, 'status_code' => '200', 'gross_amount' => $gross, 'transaction_status' => 'settlement',
            'transaction_id' => 'mid-late-1',
            'signature_key' => hash('sha512', $code . '200' . $gross . 'SB-Mid-server-TESTKEY'),
        ];
    }

    // =============================================================== KF10

    public function test_read_notification_is_not_recreated_until_stock_recovers(): void
    {
        $op = $this->operator();

        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}/stock", ['stock_qty' => 3])->assertOk();
        $first = Notification::where('type', 'low_stock')->firstOrFail();
        $this->actingAs($op, 'sanctum')->postJson("/api/operator/notifications/{$first->notification_id}/read")->assertOk();

        // Masih menipis (episode sama) -> tidak ada notifikasi baru walau stok turun lagi.
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}/stock", ['stock_qty' => 2])->assertOk();
        $this->assertSame(1, Notification::where('type', 'low_stock')->count());

        // Stok pulih -> episode ditutup; menipis lagi -> notifikasi baru.
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}/stock", ['stock_qty' => 10])->assertOk();
        $this->assertNotNull($first->fresh()->resolved_at);
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}/stock", ['stock_qty' => 3])->assertOk();
        $this->assertSame(2, Notification::where('type', 'low_stock')->count());
        $this->assertSame(1, Notification::where('type', 'low_stock')->where('is_read', false)->count());
    }

    public function test_swap_starts_fresh_alerts_that_name_the_new_product(): void
    {
        $op = $this->operator();
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}/stock", ['stock_qty' => 2])->assertOk();

        $this->actingAs($op, 'sanctum')->postJson('/api/operator/slots/swap', [
            'slot_a_id' => $this->a1->slot_id, 'slot_b_id' => $this->a2->slot_id,
        ])->assertOk();

        // Mie Sagu (sisa 2) kini di A2: peringatan baru memakai slot & menu yang benar, yang lama ditutup.
        $new = Notification::where('slot_id', $this->a2->slot_id)->where('type', 'low_stock')->whereNull('resolved_at')->firstOrFail();
        $this->assertStringContainsString('Mie Sagu', $new->title);
        $this->assertSame(0, Notification::where('slot_id', $this->a1->slot_id)->whereNull('resolved_at')->count());
    }

    // =============================================================== KF08

    public function test_stock_cannot_drop_below_portions_reserved_by_pending_payments(): void
    {
        $op = $this->operator();
        $this->checkout($this->sagu, 3); // 3 porsi dicadangkan, belum dibayar

        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}/stock", ['stock_qty' => 2])->assertStatus(409);
        $this->assertSame(10, $this->a1->fresh()->stock_qty);

        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}/stock", ['stock_qty' => 3])->assertOk();
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}", ['stock_qty' => 1])->assertStatus(409);
    }

    public function test_set_stock_requires_a_menu_in_the_tray(): void
    {
        $empty = $this->slot('A3', null, 0);

        $this->actingAs($this->operator(), 'sanctum')
            ->putJson("/api/operator/slots/{$empty->slot_id}/stock", ['stock_qty' => 5])->assertStatus(422);
        $this->assertSame(0, $empty->fresh()->stock_qty);
    }

    public function test_tray_with_active_order_cannot_be_deactivated_or_emptied(): void
    {
        $op = $this->operator();
        $this->checkout($this->sagu, 1);

        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}", ['is_active' => false])->assertStatus(409);
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/slots/{$this->a1->slot_id}", ['product_id' => null])->assertStatus(409);
        $this->assertTrue($this->a1->fresh()->is_active);
    }

    public function test_emptying_a_tray_also_zeroes_its_stock(): void
    {
        $this->actingAs($this->operator(), 'sanctum')
            ->putJson("/api/operator/slots/{$this->a2->slot_id}", ['product_id' => null])->assertOk();

        $fresh = $this->a2->fresh();
        $this->assertNull($fresh->product_id);
        $this->assertSame(0, $fresh->stock_qty);
    }

    public function test_alerts_ignore_inactive_trays(): void
    {
        $this->a1->update(['stock_qty' => 0, 'is_active' => false]);

        $this->actingAs($this->operator(), 'sanctum')->getJson('/api/operator/alerts')
            ->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_swap_keeps_stock_history_consistent_for_both_trays(): void
    {
        $this->a2->update(['stock_qty' => 4]);

        $this->actingAs($this->operator(), 'sanctum')->postJson('/api/operator/slots/swap', [
            'slot_a_id' => $this->a1->slot_id, 'slot_b_id' => $this->a2->slot_id,
        ])->assertOk();

        $this->assertSame(4, $this->a1->fresh()->stock_qty);
        $this->assertSame(10, $this->a2->fresh()->stock_qty);

        $m1 = StockMovement::where('slot_id', $this->a1->slot_id)->firstOrFail();
        $this->assertSame([10, 4, -6], [$m1->stock_before, $m1->stock_after, $m1->qty_change]);
        $m2 = StockMovement::where('slot_id', $this->a2->slot_id)->firstOrFail();
        $this->assertSame([4, 10, 6], [$m2->stock_before, $m2->stock_after, $m2->qty_change]);
        $this->assertStringContainsString('ditukar', $m1->note);
    }

    // =============================================================== KF07

    public function test_menu_names_must_be_unique_ignoring_case(): void
    {
        $op = $this->operator();
        $empty = $this->slot('A3', null, 0);

        $this->actingAs($op, 'sanctum')->postJson('/api/operator/product/add', [
            'product_name' => 'mie SAGU', 'price' => 15000, 'slot_id' => $empty->slot_id,
        ])->assertStatus(422);
        $this->assertSame(2, Product::count());

        $this->actingAs($op, 'sanctum')->putJson("/api/operator/product/update/{$this->roti->product_id}", [
            'product_name' => 'MIE SAGU', 'price' => 12000,
        ])->assertStatus(422);

        // Nama sendiri (tanpa mengubah nama) tetap boleh.
        $this->actingAs($op, 'sanctum')->putJson("/api/operator/product/update/{$this->roti->product_id}", [
            'product_name' => 'Roti Lutik', 'price' => 13000,
        ])->assertOk();
    }

    public function test_price_change_is_recorded_with_old_and_new_price(): void
    {
        $op = $this->operator();

        $this->actingAs($op, 'sanctum')->putJson("/api/operator/product/update/{$this->sagu->product_id}", [
            'product_name' => 'Mie Sagu', 'price' => 20000,
        ])->assertOk();

        $log = AuditLog::where('action', 'PRODUCT_PRICE_CHANGE')->firstOrFail();
        $this->assertStringContainsString('Rp 18.000 -> Rp 20.000', $log->description);
        $this->assertSame(20000, (int) round((float) $this->sagu->fresh()->price));
    }

    public function test_replacing_or_deleting_a_menu_removes_its_old_uploaded_photo(): void
    {
        $op = $this->operator();
        Storage::disk('public')->put('products/lama.png', base64_decode(self::PNG));
        $this->sagu->update(['image_url' => 'products/lama.png']);

        $this->actingAs($op, 'sanctum')->post("/api/operator/product/update/{$this->sagu->product_id}", [
            'product_name' => 'Mie Sagu', 'price' => 18000,
            'image' => UploadedFile::fake()->createWithContent('baru.png', base64_decode(self::PNG)),
        ], ['Accept' => 'application/json'])->assertOk();

        Storage::disk('public')->assertMissing('products/lama.png');
        $newPath = $this->sagu->fresh()->image_url;
        Storage::disk('public')->assertExists($newPath);

        // Hapus permanen (belum punya transaksi) -> foto ikut terhapus.
        $this->actingAs($op, 'sanctum')->deleteJson("/api/operator/product/{$this->sagu->product_id}")->assertOk();
        Storage::disk('public')->assertMissing($newPath);
    }

    public function test_seeded_photos_are_never_deleted(): void
    {
        Storage::disk('public')->put('menu/bawaan.jpg', base64_decode(self::PNG));
        $this->roti->update(['image_url' => 'menu/bawaan.jpg']);

        $this->actingAs($this->operator(), 'sanctum')->deleteJson("/api/operator/product/{$this->roti->product_id}")->assertOk();

        Storage::disk('public')->assertExists('menu/bawaan.jpg');
    }

    // =============================================================== KF04

    public function test_validate_reports_the_payment_window(): void
    {
        $this->postJson('/api/transactions/validate', ['items' => [['product_id' => $this->sagu->product_id, 'quantity' => 2]]])
            ->assertOk()
            ->assertJsonPath('data.valid', true)
            ->assertJsonPath('data.total_amount', 36000)
            ->assertJsonPath('data.payment_window_minutes', 15);

        $this->postJson('/api/transactions/validate', ['items' => [['product_id' => $this->sagu->product_id, 'quantity' => 11]]])
            ->assertStatus(422);
    }

    public function test_payment_after_customer_cancelled_is_flagged_for_refund_not_revived(): void
    {
        $op = $this->operator();
        $code = $this->checkout($this->sagu, 1);
        Transaction::where('order_code', $code)->update(['status' => 'cancelled']);

        $this->postJson('/api/midtrans/notification', $this->signed($code, '18000.00'))
            ->assertOk()->assertSee('perlu ditinjau', false);

        $this->assertSame('cancelled', Transaction::where('order_code', $code)->value('status'));
        $this->assertSame(10, $this->a1->fresh()->stock_qty);
        $this->assertSame(1, AuditLog::where('action', 'PAYMENT_NEEDS_REFUND')->count());

        // Webhook berulang tidak menggandakan kasus.
        $this->postJson('/api/midtrans/notification', $this->signed($code, '18000.00'))->assertOk();
        $this->assertSame(1, AuditLog::where('action', 'PAYMENT_NEEDS_REFUND')->count());

        // Operator melihatnya dan mendapat WhatsApp.
        $res = $this->actingAs($op, 'sanctum')->getJson('/api/operator/payments/issues')->assertOk();
        $res->assertJsonPath('data.count', 1)
            ->assertJsonPath('data.issues.0.type', 'needs_refund')
            ->assertJsonPath('data.issues.0.order_code', $code)
            ->assertJsonPath('data.issues.0.amount', 18000);
        Http::assertSent(fn ($r) => str_contains($r->url(), 'fonnte.com')
            && ($r['target'] ?? null) === '6281299990001'
            && str_contains((string) $r['message'], 'PERLU REFUND'));
    }

    public function test_late_payment_after_expiry_is_accepted_only_if_stock_is_still_there(): void
    {
        $code = $this->checkout($this->sagu, 2);
        Transaction::where('order_code', $code)->update(['status' => 'expired', 'expired_at' => now()->subMinute()]);

        // Stok masih ada -> dibayar terlambat tetap diterima.
        $this->postJson('/api/midtrans/notification', $this->signed($code, '36000.00'))->assertOk();
        $this->assertContains(Transaction::where('order_code', $code)->value('status'), ['paid', 'processing']);
        $this->assertSame(8, $this->a1->fresh()->stock_qty);

        // Kasus kedua: stok sudah habis saat uang masuk -> tidak dipaksakan, ditandai refund.
        $code2 = $this->checkout($this->roti, 1);
        Transaction::where('order_code', $code2)->update(['status' => 'expired', 'expired_at' => now()->subMinute()]);
        $this->a2->update(['stock_qty' => 0]);

        $this->postJson('/api/midtrans/notification', $this->signed($code2, '12000.00'))->assertOk();
        $this->assertSame('expired', Transaction::where('order_code', $code2)->value('status'));
        $this->assertSame(1, AuditLog::where('action', 'PAYMENT_NEEDS_REFUND')->count());
    }

    public function test_amount_mismatch_with_valid_signature_is_listed_but_forged_ones_are_not(): void
    {
        $op = $this->operator();
        $code = $this->checkout($this->sagu, 1);

        $this->postJson('/api/midtrans/notification', $this->signed($code, '1.00'))->assertStatus(422);
        $forged = $this->signed($code, '18000.00');
        $forged['signature_key'] = 'palsu';
        $this->postJson('/api/midtrans/notification', $forged)->assertStatus(403);

        $issues = $this->actingAs($op, 'sanctum')->getJson('/api/operator/payments/issues')->assertOk()->json('data.issues');
        $this->assertCount(1, $issues);
        $this->assertSame('amount_mismatch', $issues[0]['type']);
    }

    public function test_payment_issues_endpoint_is_operator_only_and_empty_by_default(): void
    {
        $this->getJson('/api/operator/payments/issues')->assertStatus(401);
        $this->actingAs(User::factory()->create(), 'sanctum')->getJson('/api/operator/payments/issues')->assertStatus(403);
        $this->actingAs($this->operator(), 'sanctum')->getJson('/api/operator/payments/issues')
            ->assertOk()->assertJsonPath('data.count', 0);
    }

    // =============================================================== KF06

    public function test_order_export_includes_unpaid_orders_and_honours_filters(): void
    {
        $op = $this->operator();
        $paid = $this->checkout($this->sagu, 1);
        Transaction::where('order_code', $paid)->update(['status' => 'paid', 'paid_at' => now()]);
        $pending = $this->checkout($this->roti, 1);
        $cancelled = $this->checkout($this->roti, 1);
        Transaction::where('order_code', $cancelled)->update(['status' => 'cancelled']);

        $all = $this->actingAs($op, 'sanctum')->get('/api/operator/orders/export?format=csv')->assertOk();
        $this->assertStringContainsString('text/csv', $all->headers->get('Content-Type'));
        $this->assertStringContainsString('daftar-transaksi', $all->headers->get('Content-Disposition'));
        foreach ([$paid, $pending, $cancelled] as $code) {
            $this->assertStringContainsString($code, $all->getContent());
        }

        $onlyCancelled = $this->actingAs($op, 'sanctum')->get('/api/operator/orders/export?format=csv&status=cancelled')->getContent();
        $this->assertStringContainsString($cancelled, $onlyCancelled);
        $this->assertStringNotContainsString($paid, $onlyCancelled);
        $this->assertStringNotContainsString($pending, $onlyCancelled);

        $search = $this->actingAs($op, 'sanctum')->get('/api/operator/orders/export?format=csv&q=Mie%20Sagu')->getContent();
        $this->assertStringContainsString($paid, $search);
        $this->assertStringNotContainsString($cancelled, $search);

        $xlsx = $this->actingAs($op, 'sanctum')->get('/api/operator/orders/export')->assertOk();
        $this->assertStringContainsString('spreadsheetml', $xlsx->headers->get('Content-Type'));
        $this->assertStringStartsWith('PK', $xlsx->getContent());
    }

    public function test_order_export_requires_operator_and_valid_filters(): void
    {
        $this->getJson('/api/operator/orders/export')->assertStatus(401);
        $this->actingAs(User::factory()->create(), 'sanctum')->getJson('/api/operator/orders/export')->assertStatus(403);
        $this->actingAs($this->operator(), 'sanctum')->getJson('/api/operator/orders/export?status=ngawur')->assertStatus(422);
    }
}
