<?php

namespace App\Http\Controllers\Api\Customer;

use App\Http\Controllers\Controller;
use App\Http\Resources\UserResource;
use App\Models\AuditLog;
use App\Models\User;
use App\Rules\IndonesianPhoneNumber;
use App\Services\Whatsapp\FonnteService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;

/** Registrasi, OTP WhatsApp, login, logout, dan reset kata sandi untuk pelanggan. */
class AuthController extends Controller
{
    /** Aksi OTP yang boleh menghasilkan token login. */
    private const LOGIN_ACTIONS = ['register', 'login'];

    public function __construct(protected FonnteService $fonnte)
    {
    }

    /** Cari akun customer berdasarkan nomor dalam format 62xxx / 08xxx / 8xxx. */
    protected function findCustomerByPhone(string $rawPhone): ?User
    {
        return User::customers()->withPhone($rawPhone)->first();
    }

    /** Pencarian lintas role, hanya untuk mendeteksi bentrok saat registrasi. */
    protected function findAnyByPhone(string $rawPhone): ?User
    {
        return User::withPhone($rawPhone)->first();
    }

    protected function otpFailure(array $otp): JsonResponse
    {
        $status = isset($otp['retry_after']) ? 429 : 502;
        $errors = isset($otp['retry_after']) ? ['retry_after' => $otp['retry_after']] : null;

        return ApiResponse::error($otp['message'], $status, $errors);
    }

    protected function issueToken(User $user): string
    {
        return $user->createToken('customer-app', ['customer'])->plainTextToken;
    }

    /**
     * Registrasi: akun dibuat TIDAK terverifikasi, lalu OTP dikirim via Fonnte.
     * Akun baru aktif dipakai (login/token) hanya setelah OTP diverifikasi.
     */
    public function register(Request $request): JsonResponse
    {
        $data = $request->validate([
            'name' => 'nullable|string|min:3|max:100',
            'full_name' => 'nullable|string|min:3|max:100',
            'phone' => ['required', 'string', new IndonesianPhoneNumber()],
            'email' => 'required|email|max:100',
            'password' => 'required|string|min:8|max:72',
        ]);

        $fullName = trim($data['full_name'] ?? $data['name'] ?? '');
        if ($fullName === '') {
            return ApiResponse::error('Nama lengkap wajib diisi.', 422);
        }

        $phone = $this->fonnte->formatPhoneNumber($data['phone']);
        $email = strtolower($data['email']);

        $byPhone = $this->findAnyByPhone($data['phone']);
        $byEmail = User::where('email', $email)->first();

        // Akun yang sudah terverifikasi tidak boleh ditimpa lewat register.
        foreach ([$byPhone, $byEmail] as $found) {
            if ($found && ($found->role !== 'customer' || $found->is_verified)) {
                return ApiResponse::error('Nomor WhatsApp atau email sudah terdaftar. Silakan masuk.', 409);
            }
        }
        if ($byPhone && $byEmail && $byPhone->user_id !== $byEmail->user_id) {
            return ApiResponse::error('Nomor WhatsApp atau email sudah terdaftar. Silakan masuk.', 409);
        }

        // Percobaan daftar ulang yang belum diverifikasi: perbarui datanya.
        $user = $byPhone ?? $byEmail;
        $attributes = [
            'full_name' => $fullName,
            'email' => $email,
            'phone' => $phone,
            'password_hash' => Hash::make($data['password']),
            'is_active' => true,
            'is_verified' => false,
        ];

        if ($user) {
            $user->update($attributes);
        } else {
            $user = User::create($attributes + ['role' => 'customer']);
        }

        $otp = $this->fonnte->sendOtp($phone, 'register');

        AuditLog::record(
            action: 'CUSTOMER_REGISTER',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Registrasi customer: {$fullName} ({$phone})",
            actorType: 'customer',
            userId: $user->user_id
        );

        // Akun sudah tersimpan; bila OTP gagal terkirim, pengguna bisa memakai "kirim ulang".
        if (! $otp['success'] && ! isset($otp['retry_after'])) {
            return ApiResponse::error($otp['message'], 502, ['phone' => $phone, 'account_created' => true]);
        }

        return ApiResponse::success([
            'phone' => $phone,
            'otp' => $otp,
        ], 'Registrasi berhasil. Kode OTP telah dikirim ke WhatsApp Anda.', 201);
    }

    /** Kirim ulang OTP. Respons selalu sama agar nomor terdaftar tidak bisa ditebak. */
    public function sendOtp(Request $request): JsonResponse
    {
        $data = $request->validate([
            'phone' => ['required', 'string', new IndonesianPhoneNumber()],
            'action' => 'nullable|string|in:register,login',
        ]);

        $action = $data['action'] ?? 'login';
        $user = $this->findCustomerByPhone($data['phone']);

        $eligible = $user && $user->is_active && (
            ($action === 'register' && ! $user->is_verified) ||
            ($action === 'login' && $user->is_verified)
        );

        if (! $eligible) {
            return ApiResponse::success(['expires_in_seconds' => 300], 'Jika nomor terdaftar, kode OTP akan dikirim ke WhatsApp.');
        }

        $otp = $this->fonnte->sendOtp($this->fonnte->formatPhoneNumber($data['phone']), $action);

        return $otp['success']
            ? ApiResponse::success($otp, $otp['message'])
            : $this->otpFailure($otp);
    }

    /** Verifikasi OTP 4 digit dan keluarkan token login. */
    public function verifyOtp(Request $request): JsonResponse
    {
        $data = $request->validate([
            'phone' => 'required|string',
            'otp_code' => 'required|string|max:10',
            'action' => 'nullable|string|in:register,login',
        ]);

        $action = $data['action'] ?? 'register';
        if (! in_array($action, self::LOGIN_ACTIONS, true)) {
            return ApiResponse::error('Aksi OTP tidak valid.', 422);
        }

        $user = $this->findCustomerByPhone($data['phone']);
        $verification = $this->fonnte->verifyOtp($data['phone'], $data['otp_code'], $action);

        if (! $verification['success'] || ! $user) {
            return ApiResponse::error($verification['message'] ?? 'Kode OTP tidak valid.', 422);
        }

        if (! $user->is_active) {
            return ApiResponse::error('Akun Anda dinonaktifkan.', 403);
        }

        if (! $user->is_verified) {
            $user->update(['is_verified' => true]);
        }

        AuditLog::record(
            action: 'LOGIN_OTP_WHATSAPP',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Verifikasi WhatsApp OTP ({$action}): {$user->phone}",
            actorType: 'customer',
            userId: $user->user_id
        );

        return ApiResponse::success([
            'token' => $this->issueToken($user),
            'user' => new UserResource($user),
        ], 'Verifikasi OTP berhasil, Anda telah masuk.');
    }

    /** Login nomor WhatsApp / email + kata sandi. */
    public function login(Request $request): JsonResponse
    {
        $data = $request->validate([
            'phone' => 'nullable|string',
            'email' => 'nullable|email',
            'password' => 'required|string',
        ]);

        $user = null;
        if (! empty($data['phone'])) {
            $user = $this->findCustomerByPhone($data['phone']);
        } elseif (! empty($data['email'])) {
            $user = User::customers()->where('email', strtolower($data['email']))->first();
        }

        if (! $user || ! Hash::check($data['password'], (string) $user->password_hash)) {
            return ApiResponse::error('Nomor WhatsApp atau kata sandi tidak sesuai.', 401);
        }

        if (! $user->is_active) {
            return ApiResponse::error('Akun Anda dinonaktifkan.', 403);
        }

        if (! $user->is_verified) {
            return ApiResponse::error(
                'Nomor WhatsApp belum diverifikasi. Selesaikan verifikasi OTP terlebih dahulu.',
                403,
                ['needs_verification' => true, 'phone' => $this->fonnte->formatPhoneNumber((string) $user->phone)]
            );
        }

        AuditLog::record(
            action: 'CUSTOMER_LOGIN',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Customer login: {$user->phone}",
            actorType: 'customer',
            userId: $user->user_id
        );

        return ApiResponse::success([
            'token' => $this->issueToken($user),
            'user' => new UserResource($user),
        ], 'Login berhasil.');
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()?->delete();

        return ApiResponse::success(null, 'Anda telah keluar.');
    }

    /** Lupa kata sandi: respons seragam agar nomor terdaftar tidak bisa ditebak. */
    public function forgotPassword(Request $request): JsonResponse
    {
        $data = $request->validate([
            'phone' => ['required', 'string', new IndonesianPhoneNumber()],
        ]);

        $user = $this->findCustomerByPhone($data['phone']);

        if ($user && $user->is_active && $user->is_verified) {
            $otp = $this->fonnte->sendOtp($this->fonnte->formatPhoneNumber($data['phone']), 'reset_password');
            if (! $otp['success'] && isset($otp['retry_after'])) {
                return $this->otpFailure($otp);
            }
        }

        return ApiResponse::success(null, 'Jika nomor terdaftar, kode OTP reset kata sandi telah dikirim ke WhatsApp.');
    }

    public function resetPassword(Request $request): JsonResponse
    {
        $data = $request->validate([
            'phone' => 'required|string',
            'otp_code' => 'required|string|max:10',
            'password' => 'required|string|min:8|max:72|confirmed',
        ]);

        $verification = $this->fonnte->verifyOtp($data['phone'], $data['otp_code'], 'reset_password');
        $user = $this->findCustomerByPhone($data['phone']);

        if (! $verification['success'] || ! $user) {
            return ApiResponse::error($verification['message'] ?? 'Kode OTP tidak valid.', 422);
        }

        $user->update(['password_hash' => Hash::make($data['password'])]);
        $user->tokens()->delete(); // keluarkan semua perangkat setelah ganti sandi

        AuditLog::record(
            action: 'PASSWORD_RESET',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Customer mereset password: {$user->phone}",
            actorType: 'customer',
            userId: $user->user_id
        );

        return ApiResponse::success(null, 'Kata sandi berhasil diperbarui. Silakan masuk kembali.');
    }
}
