<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\Product;
use App\Models\Transaction;
use App\Models\TransactionItem;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

/**
 * Menjalankan: php artisan test --filter=ProfileHistoryMediaTest
 * Mencakup: total pesanan = jumlah riwayat, menu favorit, ganti/hapus foto profil,
 * dan penyajian foto lewat /api/media (tanpa storage:link).
 */
class ProfileHistoryMediaTest extends TestCase
{
    use RefreshDatabase;

    /** PNG 1x1 valid, agar tidak bergantung pada ekstensi GD. */
    private const PNG = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

    private function order(User $user, Machine $machine, Product $product, string $status, int $qty = 1): Transaction
    {
        $trx = Transaction::create([
            'order_code' => 'TRX-' . date('Ymd') . '-' . strtoupper(substr(md5(uniqid('', true)), 0, 6)),
            'machine_id' => $machine->machine_id,
            'user_id' => $user->user_id,
            'total_amount' => $product->price * $qty,
            'status' => $status,
            'expired_at' => now()->addMinutes(15),
        ]);
        TransactionItem::create([
            'transaction_id' => $trx->transaction_id,
            'product_id' => $product->product_id,
            'quantity' => $qty,
            'unit_price' => $product->price,
            'subtotal' => $product->price * $qty,
        ]);

        return $trx;
    }

    public function test_total_orders_follows_history_and_ignores_unpaid(): void
    {
        $user = User::factory()->create();
        $machine = Machine::create(['machine_code' => 'HP-T', 'machine_name' => 'Kios', 'location' => 'Batam', 'status' => 'online', 'created_at' => now()]);
        $sagu = Product::create(['product_name' => 'Mie Sagu', 'category' => 'Makanan Berat', 'price' => 18000, 'is_active' => true]);
        $roti = Product::create(['product_name' => 'Roti Lutik', 'category' => 'Makanan Berat', 'price' => 12000, 'is_active' => true]);

        $this->order($user, $machine, $sagu, 'completed', 2);
        $this->order($user, $machine, $roti, 'completed');
        $this->order($user, $machine, $sagu, 'processing');
        // Tidak boleh dihitung: tagihan yang tidak pernah dibayar.
        $this->order($user, $machine, $roti, 'pending');
        $this->order($user, $machine, $roti, 'expired');
        $this->order($user, $machine, $roti, 'cancelled');

        $history = $this->actingAs($user, 'sanctum')->getJson('/api/orders/history')->assertOk()->json('data');
        $profile = $this->actingAs($user, 'sanctum')->getJson('/api/user/profile')->assertOk();

        $this->assertCount(3, $history);
        $profile->assertJsonPath('data.totalOrders', 3);
        $profile->assertJsonPath('data.favoriteMenu', 'Mie Sagu'); // 2 + 1 porsi
    }

    public function test_user_without_orders_has_zero_total_and_no_favorite(): void
    {
        $user = User::factory()->create();

        $this->actingAs($user, 'sanctum')->getJson('/api/user/profile')
            ->assertOk()
            ->assertJsonPath('data.totalOrders', 0)
            ->assertJsonPath('data.favoriteMenu', null);
    }

    public function test_avatar_can_be_uploaded_served_through_media_route_and_removed(): void
    {
        Storage::fake('public');
        $user = User::factory()->create();

        $file = UploadedFile::fake()->createWithContent('foto.png', base64_decode(self::PNG));

        $res = $this->actingAs($user, 'sanctum')
            ->post('/api/user/profile', ['name' => $user->full_name, 'email' => $user->email, 'avatar' => $file], ['Accept' => 'application/json'])
            ->assertOk();

        $url = $res->json('data.avatar_url');
        $this->assertStringContainsString('/api/media/avatars/', $url);

        $stored = $user->fresh()->avatar_url;
        Storage::disk('public')->assertExists($stored);

        // Foto bisa diambil publik tanpa storage:link (dan tanpa login, seperti Image.network).
        $this->get('/api/media/' . $stored)->assertOk()->assertHeader('Content-Type', 'image/png');

        // Hapus foto.
        $this->actingAs($user, 'sanctum')
            ->post('/api/user/profile', ['name' => $user->full_name, 'email' => $user->email, 'remove_avatar' => '1'], ['Accept' => 'application/json'])
            ->assertOk()
            ->assertJsonPath('data.avatar_url', null);

        Storage::disk('public')->assertMissing($stored);
        $this->assertNull($user->fresh()->avatar_url);
    }

    public function test_media_route_rejects_traversal_unknown_dirs_and_non_images(): void
    {
        Storage::fake('public');
        Storage::disk('public')->put('avatars/rahasia.txt', 'x');
        Storage::disk('public')->put('private/a.png', base64_decode(self::PNG));

        $this->get('/api/media/avatars/rahasia.txt')->assertNotFound();
        $this->get('/api/media/private/a.png')->assertNotFound();
        $this->get('/api/media/avatars/../private/a.png')->assertNotFound();
        $this->get('/api/media/avatars/tidak-ada.png')->assertNotFound();
    }

    public function test_query_exception_never_leaks_sql_to_clients(): void
    {
        config(['app.debug' => false]);

        \Illuminate\Support\Facades\Route::get('/api/_boom', fn () => \Illuminate\Support\Facades\DB::select('select * from tabel_yang_tidak_ada'));

        $res = $this->getJson('/api/_boom');

        $res->assertStatus(500)->assertJsonPath('status', 'error');
        $body = strtolower((string) $res->getContent());
        $this->assertStringNotContainsString('sqlstate', $body);
        $this->assertStringNotContainsString('tabel_yang_tidak_ada', $body);
        $this->assertStringNotContainsString('debug', $body);
    }
}
