<?php

namespace App\Http\Controllers\Api\Customer;

use App\Http\Controllers\Controller;
use App\Http\Resources\UserResource;
use App\Models\AuditLog;
use App\Models\User;
use App\Services\Auth\GoogleIdTokenVerifier;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

class GoogleAuthController extends Controller
{
    public function __construct(protected GoogleIdTokenVerifier $verifier)
    {
    }

    /**
     * Daftar / masuk dengan Google.
     * Aplikasi mengirim ID Token; server memverifikasinya, lalu membuat atau menautkan akun
     * dan menerbitkan token Sanctum yang sama seperti login biasa.
     */
    public function login(Request $request): JsonResponse
    {
        $data = $request->validate([
            'id_token' => 'required|string|max:4096',
        ]);

        $claims = $this->verifier->verify($data['id_token']);
        if (! $claims) {
            return ApiResponse::error('Token Google tidak valid. Silakan coba lagi.', 401);
        }

        if (empty($claims['email']) || ! filter_var($claims['email_verified'] ?? false, FILTER_VALIDATE_BOOLEAN)) {
            return ApiResponse::error('Email Google Anda belum terverifikasi.', 422);
        }

        $googleId = (string) $claims['sub'];
        $email = strtolower((string) $claims['email']);

        $user = User::where('google_id', $googleId)->first();
        $isNew = false;

        if (! $user) {
            $byEmail = User::where('email', $email)->first();

            if ($byEmail) {
                // Akun operator/admin tidak boleh dimasuki lewat Google pelanggan.
                if ($byEmail->role !== 'customer') {
                    return ApiResponse::error('Email ini tidak dapat dipakai untuk masuk dengan Google.', 409);
                }

                // Pendaftaran form yang belum diverifikasi OTP bisa saja dibuat orang lain dengan
                // email ini. Google membuktikan pemilik email, jadi kredensial lama dicabut.
                if (! $byEmail->is_verified) {
                    $byEmail->phone = null;
                    $byEmail->password_hash = Hash::make(Str::random(40));
                    $byEmail->is_verified = true;
                }

                $byEmail->google_id = $googleId;
                $byEmail->save();
                $user = $byEmail;
            } else {
                $name = trim((string) ($claims['name'] ?? ''));
                if ($name === '') {
                    $name = Str::before($email, '@');
                }

                $user = User::create([
                    'full_name' => mb_substr($name, 0, 100),
                    'email' => $email,
                    'phone' => null, // Google tidak memberi nomor HP
                    'google_id' => $googleId,
                    // Kolom wajib terisi; acak agar akun Google tidak bisa masuk dengan kata sandi.
                    'password_hash' => Hash::make(Str::random(40)),
                    'role' => 'customer',
                    'is_active' => true,
                    'is_verified' => true, // email sudah diverifikasi Google
                    'avatar_url' => $claims['picture'] ?? null,
                ]);
                $isNew = true;
            }
        }

        if (! $user->is_active) {
            return ApiResponse::error('Akun Anda dinonaktifkan.', 403);
        }

        AuditLog::record(
            action: $isNew ? 'CUSTOMER_REGISTER_GOOGLE' : 'CUSTOMER_LOGIN_GOOGLE',
            entityType: 'user',
            entityId: $user->user_id,
            description: ($isNew ? 'Registrasi' : 'Login') . " Google: {$user->email}",
            actorType: 'customer',
            userId: $user->user_id
        );

        return ApiResponse::success([
            'token' => $user->createToken('customer-app', ['customer'])->plainTextToken,
            'user' => new UserResource($user),
            'is_new_user' => $isNew,
        ], $isNew ? 'Akun berhasil dibuat.' : 'Login berhasil.');
    }
}
