<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\AuditLog;
use App\Models\User;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\PersonalAccessToken;

/**
 * Profil operator. Akun operator diberikan oleh developer, jadi dari aplikasi
 * operator hanya boleh mengganti foto profil. Nama, email, nomor HP, dan kata
 * sandi dikelola developer.
 */
class ProfileController extends Controller
{
    public function update(Request $request): JsonResponse
    {
        // Endpoint lama: tolak perubahan data akun selain foto.
        if ($request->hasAny(['name', 'full_name', 'email', 'phone'])) {
            return ApiResponse::error(
                'Nama, email, dan nomor HP operator hanya dapat diubah oleh developer.',
                403
            );
        }

        return $this->updateAvatar($request);
    }

    public function updateAvatar(Request $request): JsonResponse
    {
        $user = $request->user();

        $request->validate([
            'avatar' => 'nullable|image|mimes:jpg,jpeg,png,webp|max:5120',
            'remove_avatar' => 'nullable|boolean',
        ]);

        if (! $request->hasFile('avatar') && ! $request->boolean('remove_avatar')) {
            return ApiResponse::error('Pilih foto profil baru atau hapus foto lama.', 422);
        }

        if ($request->hasFile('avatar')) {
            $this->deleteStoredAvatar($user);
            $user->avatar_url = $request->file('avatar')->store('avatars', 'public');
        } else {
            $this->deleteStoredAvatar($user);
            $user->avatar_url = null;
        }
        $user->save();

        AuditLog::record(
            action: 'OPERATOR_AVATAR_UPDATE',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Operator {$user->full_name} memperbarui foto profil",
            actorType: 'operator',
            userId: $user->user_id
        );

        return ApiResponse::success([
            'name' => $user->full_name,
            'email' => $user->email,
            'phone' => $user->phone,
            'avatar_url' => PublicUrl::make($user->avatar_url) ?: 'assets/images/operator.jpg',
        ], 'Foto profil operator diperbarui.');
    }

    /** Hapus file foto lama dari storage (foto dari URL luar, mis. Google, tidak disentuh). */
    private function deleteStoredAvatar(User $user): void
    {
        $path = (string) $user->avatar_url;
        if ($path !== '' && ! preg_match('#^(https?://|assets/)#i', $path)) {
            Storage::disk('public')->delete($path);
        }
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
