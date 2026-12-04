<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Models\AuditLog;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\Rule;
use Laravel\Sanctum\PersonalAccessToken;

/** Ubah profil dan kata sandi operator. (Nomor HP = identitas login, tidak diubah di sini.) */
class ProfileController extends Controller
{
    public function update(Request $request): JsonResponse
    {
        $user = $request->user();
        $data = $request->validate([
            'name' => 'sometimes|required|string|max:100',
            'email' => ['sometimes', 'required', 'email', 'max:100', Rule::unique('users', 'email')->ignore($user->user_id, 'user_id')],
        ]);

        $user->update([
            'full_name' => $data['name'] ?? $user->full_name,
            'email' => isset($data['email']) ? strtolower($data['email']) : $user->email,
        ]);

        AuditLog::record(
            action: 'OPERATOR_PROFILE_UPDATE',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Operator {$user->full_name} memperbarui profil",
            actorType: 'operator',
            userId: $user->user_id
        );

        return ApiResponse::success([
            'name' => $user->full_name,
            'email' => $user->email,
            'phone' => $user->phone,
        ], 'Profil diperbarui.');
    }

    public function changePassword(Request $request): JsonResponse
    {
        $user = $request->user();
        $data = $request->validate([
            'current_password' => 'required|string',
            'new_password' => 'required|string|min:8|max:100|different:current_password',
        ]);

        if (! Hash::check($data['current_password'], (string) $user->password_hash)) {
            return ApiResponse::error('Kata sandi saat ini tidak sesuai.', 422);
        }

        $user->update(['password_hash' => Hash::make($data['new_password'])]);

        // Cabut sesi lain; sesi yang dipakai sekarang tetap berlaku.
        $token = $user->currentAccessToken();
        $currentId = $token instanceof PersonalAccessToken ? $token->id : null;
        $user->tokens()->when($currentId, fn ($q) => $q->where('id', '!=', $currentId))->delete();

        AuditLog::record(
            action: 'OPERATOR_PASSWORD_CHANGE',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Operator {$user->full_name} mengganti kata sandi",
            actorType: 'operator',
            userId: $user->user_id
        );

        return ApiResponse::success(null, 'Kata sandi berhasil diganti.');
    }
}
