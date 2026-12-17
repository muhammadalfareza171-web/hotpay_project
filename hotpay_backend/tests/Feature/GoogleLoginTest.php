<?php

namespace Tests\Feature;

use App\Models\User;
use App\Services\Auth\GoogleIdTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

/**
 * POST /api/auth/google: ID Token Google -> token Sanctum.
 * Verifikasi ke Google diganti stub; yang diuji adalah pencocokan "aud" dan alur akun.
 *
 * Menjalankan: php artisan test --filter=GoogleLoginTest
 */
class GoogleLoginTest extends TestCase
{
    use RefreshDatabase;

    private const WEB = 'web-client.apps.googleusercontent.com';
    private const ANDROID = 'android-client.apps.googleusercontent.com';

    protected function setUp(): void
    {
        parent::setUp();

        config([
            'services.google.client_id' => self::WEB,
            'services.google.client_ids' => [self::ANDROID],
        ]);
    }

    /** Token palsu: "aud" ikut disimpan di string token agar stub bisa mencocokkan. */
    private function fakeVerifier(array $claims, string $tokenAud): void
    {
        $this->app->instance(GoogleIdTokenVerifier::class, new class($claims, $tokenAud) extends GoogleIdTokenVerifier {
            public function __construct(private array $claims, private string $aud)
            {
            }

            protected function verifyWith(string $clientId, string $idToken): array|false
            {
                return $clientId === $this->aud ? $this->claims : false;
            }
        });
    }

    private function claims(array $over = []): array
    {
        return $over + [
            'sub' => '1122334455',
            'email' => 'Budi@Example.com',
            'email_verified' => true,
            'name' => 'Budi',
            'picture' => 'https://lh3.googleusercontent.com/a/x',
        ];
    }

    public function test_web_client_token_creates_account_and_returns_sanctum_token(): void
    {
        $this->fakeVerifier($this->claims(), self::WEB);

        $this->postJson('/api/auth/google', ['id_token' => 'abc'])
            ->assertOk()
            ->assertJsonPath('data.is_new_user', true)
            ->assertJsonPath('data.user.has_google', true)
            ->assertJsonPath('data.user.needs_phone', true)
            ->assertJsonStructure(['data' => ['token']]);

        $this->assertDatabaseHas('users', ['email' => 'budi@example.com', 'google_id' => '1122334455']);
    }

    public function test_android_client_token_is_accepted(): void
    {
        $this->fakeVerifier($this->claims(), self::ANDROID);

        $this->postJson('/api/auth/google', ['id_token' => 'abc'])->assertOk();
    }

    public function test_token_for_unknown_client_is_rejected(): void
    {
        $this->fakeVerifier($this->claims(), 'client-lain.apps.googleusercontent.com');

        $this->postJson('/api/auth/google', ['id_token' => 'abc'])->assertStatus(401);
        $this->assertDatabaseCount('users', 0);
    }

    public function test_unverified_google_email_is_rejected(): void
    {
        $this->fakeVerifier($this->claims(['email_verified' => false]), self::WEB);

        $this->postJson('/api/auth/google', ['id_token' => 'abc'])->assertStatus(422);
    }

    public function test_returned_token_works_on_protected_endpoint(): void
    {
        $this->fakeVerifier($this->claims(), self::WEB);

        $token = $this->postJson('/api/auth/google', ['id_token' => 'abc'])->json('data.token');

        $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson('/api/user/profile')
            ->assertOk()
            ->assertJsonPath('data.has_google', true);
    }

    public function test_operator_email_cannot_be_taken_over_via_google(): void
    {
        User::create([
            'full_name' => 'Op', 'email' => 'budi@example.com', 'phone' => '081200000001',
            'password_hash' => Hash::make('x'), 'role' => 'operator', 'is_active' => true, 'is_verified' => true,
        ]);
        $this->fakeVerifier($this->claims(), self::WEB);

        $this->postJson('/api/auth/google', ['id_token' => 'abc'])->assertStatus(409);
    }
}
