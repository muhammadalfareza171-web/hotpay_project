<?php

namespace Tests\Feature;

use App\Models\Otp;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

/**
 * Alur "Lengkapi Akun" untuk akun yang dibuat lewat Google (phone = null):
 * kirim OTP -> verifikasi -> nomor tersimpan, kata sandi opsional.
 *
 * Menjalankan: php artisan test --filter=GooglePhoneLinkTest
 */
class GooglePhoneLinkTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        config(['fonnte.token' => 'test-fonnte-token']);
        Http::fake(['api.fonnte.com/*' => Http::response(['status' => true], 200)]);
    }

    private function makeUser(array $attrs = []): User
    {
        static $n = 0;
        $n++;

        return User::create($attrs + [
            'full_name' => "Pengguna {$n}",
            'email' => "user{$n}@example.com",
            'phone' => null,
            'password_hash' => Hash::make('acak-tidak-diketahui-' . $n),
            'role' => 'customer',
            'is_active' => true,
            'is_verified' => true,
        ]);
    }

    private function googleUser(array $attrs = []): User
    {
        return $this->makeUser($attrs + ['google_id' => 'google-' . uniqid()]);
    }

    private function pendingOtp(string $phone, string $code = '4321', string $action = 'attach_phone'): void
    {
        Otp::create([
            'phone' => $phone, 'otp_code' => $code, 'action' => $action,
            'status' => 'pending', 'attempts' => 0, 'expires_at' => now()->addMinutes(5),
        ]);
    }

    public function test_profile_reports_that_a_google_account_needs_a_phone(): void
    {
        $user = $this->googleUser();

        $this->actingAs($user, 'sanctum')->getJson('/api/user/profile')
            ->assertOk()
            ->assertJsonPath('data.needs_phone', true)
            ->assertJsonPath('data.has_google', true);
    }

    public function test_send_otp_uses_the_attach_phone_action(): void
    {
        $user = $this->googleUser();

        $this->actingAs($user, 'sanctum')->postJson('/api/user/phone/otp', ['phone' => '081299900001'])
            ->assertOk();

        $this->assertDatabaseHas('otps', ['phone' => '6281299900001', 'action' => 'attach_phone', 'status' => 'pending']);
        Http::assertSent(fn ($r) => str_contains($r->url(), 'fonnte.com'));
    }

    public function test_verify_saves_the_phone_and_the_optional_password_allows_phone_login(): void
    {
        $user = $this->googleUser();
        $this->pendingOtp('6281299900002');

        $this->actingAs($user, 'sanctum')->postJson('/api/user/phone/verify', [
            'phone' => '081299900002', 'otp_code' => '4321', 'password' => 'sandi-baru-123',
        ])->assertOk()->assertJsonPath('data.user.needs_phone', false);

        $this->assertSame('6281299900002', $user->fresh()->phone);

        $this->postJson('/api/auth/login', ['phone' => '081299900002', 'password' => 'sandi-baru-123'])
            ->assertOk()->assertJsonStructure(['data' => ['token']]);
    }

    public function test_verify_without_password_keeps_the_existing_password_hash(): void
    {
        $user = $this->googleUser();
        $hash = $user->password_hash;
        $this->pendingOtp('6281299900003');

        $this->actingAs($user, 'sanctum')->postJson('/api/user/phone/verify', [
            'phone' => '081299900003', 'otp_code' => '4321',
        ])->assertOk();

        $this->assertSame('6281299900003', $user->fresh()->phone);
        $this->assertSame($hash, $user->fresh()->password_hash);
    }

    public function test_short_password_is_rejected_and_phone_stays_empty(): void
    {
        $user = $this->googleUser();
        $this->pendingOtp('6281299900004');

        $this->actingAs($user, 'sanctum')->postJson('/api/user/phone/verify', [
            'phone' => '081299900004', 'otp_code' => '4321', 'password' => 'pendek',
        ])->assertStatus(422);

        $this->assertNull($user->fresh()->phone);
    }

    public function test_wrong_otp_is_rejected(): void
    {
        $user = $this->googleUser();
        $this->pendingOtp('6281299900005');

        $this->actingAs($user, 'sanctum')->postJson('/api/user/phone/verify', [
            'phone' => '081299900005', 'otp_code' => '0000',
        ])->assertStatus(422);

        $this->assertNull($user->fresh()->phone);
    }

    public function test_otp_of_another_action_cannot_attach_a_phone(): void
    {
        $user = $this->googleUser();
        $this->pendingOtp('6281299900006', '7777', 'register');

        $this->actingAs($user, 'sanctum')->postJson('/api/user/phone/verify', [
            'phone' => '081299900006', 'otp_code' => '7777',
        ])->assertStatus(422);

        $this->assertNull($user->fresh()->phone);
    }

    public function test_phone_of_a_verified_account_cannot_be_taken_and_no_otp_is_sent(): void
    {
        $this->makeUser(['phone' => '6281299900007']);
        $google = $this->googleUser();

        $this->actingAs($google, 'sanctum')->postJson('/api/user/phone/otp', ['phone' => '081299900007'])
            ->assertStatus(409);

        $this->assertDatabaseMissing('otps', ['phone' => '6281299900007']);
        Http::assertNothingSent();
    }

    public function test_verify_also_refuses_a_phone_that_belongs_to_another_verified_account(): void
    {
        $owner = $this->makeUser(['phone' => '6281299900008']);
        $google = $this->googleUser();
        $this->pendingOtp('6281299900008');

        $this->actingAs($google, 'sanctum')->postJson('/api/user/phone/verify', [
            'phone' => '081299900008', 'otp_code' => '4321',
        ])->assertStatus(409);

        $this->assertNull($google->fresh()->phone);
        $this->assertSame('6281299900008', $owner->fresh()->phone);
    }

    public function test_a_stale_unverified_signup_does_not_block_the_number(): void
    {
        $stale = $this->makeUser(['phone' => '6281299900009', 'is_verified' => false]);
        $google = $this->googleUser();
        $this->pendingOtp('6281299900009');

        $this->actingAs($google, 'sanctum')->postJson('/api/user/phone/verify', [
            'phone' => '081299900009', 'otp_code' => '4321',
        ])->assertOk();

        $this->assertSame('6281299900009', $google->fresh()->phone);
        $this->assertNull($stale->fresh()->phone);
    }

    public function test_an_account_that_already_has_a_phone_cannot_replace_it(): void
    {
        $user = $this->googleUser(['phone' => '6281299900010']);

        $this->actingAs($user, 'sanctum')->postJson('/api/user/phone/otp', ['phone' => '081299900011'])
            ->assertStatus(409);

        $this->assertSame('6281299900010', $user->fresh()->phone);
    }

    public function test_endpoints_require_login(): void
    {
        $this->postJson('/api/user/phone/otp', ['phone' => '081299900012'])->assertStatus(401);
        $this->postJson('/api/user/phone/verify', ['phone' => '081299900012', 'otp_code' => '1234'])->assertStatus(401);
    }
}
