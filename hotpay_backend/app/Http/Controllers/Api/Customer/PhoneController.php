<?php

namespace App\Http\Controllers\Api\Customer;

use App\Http\Controllers\Controller;
use App\Http\Resources\UserResource;
use App\Models\AuditLog;
use App\Models\User;
use App\Rules\IndonesianPhoneNumber;
use App\Services\Whatsapp\FonnteService;
use App\Support\ApiResponse;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

/**
 * Melengkapi akun yang dibuat lewat Google: menautkan nomor WhatsApp (diverifikasi OTP)
 * dan, bila diisi, membuat kata sandi sehingga akun juga bisa masuk dengan nomor + sandi.
 *
 * Pengguna sudah punya token (hasil login Google), jadi endpoint ini memakai token tersebut
 * dan tidak perlu mengirim ulang ID Token Google.
 */
class PhoneController extends Controller
{
    /** Aksi OTP khusus alur ini, terpisah dari register/login/reset_password. */
    private const OTP_ACTION = 'attach_phone';

    public function __construct(protected FonnteService $fonnte)
    {
    }

    /** Kirim OTP WhatsApp ke nomor yang ingin ditautkan. */
    public function sendOtp(Request $request): JsonResponse
    {
        $user = $request->user();

        $data = $request->validate([
            'phone' => ['required', 'string', new IndonesianPhoneNumber()],
        ]);

        if (filled($user->phone)) {
            return ApiResponse::error('Akun ini sudah memiliki nomor WhatsApp.', 409);
        }

        if ($this->isTakenByAnotherAccount($user, $data['phone'])) {
            return ApiResponse::error(
                'Nomor WhatsApp ini sudah terdaftar di akun lain. Gunakan nomor lain, atau masuk dengan nomor tersebut.',
                409
            );
        }

        $otp = $this->fonnte->sendOtp($this->fonnte->formatPhoneNumber($data['phone']), self::OTP_ACTION);

        if ($otp['success']) {
            return ApiResponse::success($otp, $otp['message']);
        }

        $cooldown = isset($otp['retry_after']);

        return ApiResponse::error(
            $otp['message'],
            $cooldown ? 429 : 502,
            $cooldown ? ['retry_after' => $otp['retry_after']] : null
        );
    }

    /** Verifikasi OTP lalu simpan nomor (dan kata sandi bila diisi). */
    public function verify(Request $request): JsonResponse
    {
        $user = $request->user();

        $data = $request->validate([
            'phone' => ['required', 'string', new IndonesianPhoneNumber()],
            'otp_code' => 'required|string|max:10',
            'password' => 'nullable|string|min:8|max:72',
        ]);

        if (filled($user->phone)) {
            return ApiResponse::error('Akun ini sudah memiliki nomor WhatsApp.', 409);
        }

        if ($this->isTakenByAnotherAccount($user, $data['phone'])) {
            return ApiResponse::error('Nomor WhatsApp ini sudah terdaftar di akun lain.', 409);
        }

        $verification = $this->fonnte->verifyOtp($data['phone'], $data['otp_code'], self::OTP_ACTION);
        if (! $verification['success']) {
            return ApiResponse::error($verification['message'] ?? 'Kode OTP tidak valid.', 422);
        }

        $phone = $this->fonnte->formatPhoneNumber($data['phone']);

        try {
            DB::transaction(function () use ($user, $data, $phone) {
                // Percobaan daftar lama yang tidak pernah diverifikasi tidak boleh menahan nomor ini:
                // pengguna ini baru saja membuktikan memiliki nomornya lewat OTP.
                User::withPhone($data['phone'])
                    ->where('user_id', '!=', $user->user_id)
                    ->where('role', User::ROLE_CUSTOMER)
                    ->where('is_verified', false)
                    ->update(['phone' => null]);

                $user->phone = $phone;
                if (! empty($data['password'])) {
                    $user->password_hash = Hash::make($data['password']);
                }
                $user->save();
            });
        } catch (UniqueConstraintViolationException) {
            // Nomor direbut akun lain di antara pengecekan dan penyimpanan.
            return ApiResponse::error('Nomor WhatsApp ini sudah terdaftar di akun lain.', 409);
        }

        AuditLog::record(
            action: 'CUSTOMER_PHONE_ATTACHED',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Nomor WhatsApp ditautkan ke akun Google: {$phone}"
                . (empty($data['password']) ? '' : ' (kata sandi dibuat)'),
            actorType: 'customer',
            userId: $user->user_id
        );

        return ApiResponse::success(
            ['user' => new UserResource($user->fresh())],
            'Nomor WhatsApp berhasil diverifikasi.'
        );
    }

    /**
     * Nomor dianggap terpakai bila dimiliki akun lain yang sudah terverifikasi atau bukan customer.
     * Akun customer yang belum terverifikasi tidak menghalangi (lihat verify()).
     */
    protected function isTakenByAnotherAccount(User $user, string $rawPhone): bool
    {
        return User::withPhone($rawPhone)
            ->where('user_id', '!=', $user->user_id)
            ->where(fn ($q) => $q->where('role', '!=', User::ROLE_CUSTOMER)->orWhere('is_verified', true))
            ->exists();
    }
}
