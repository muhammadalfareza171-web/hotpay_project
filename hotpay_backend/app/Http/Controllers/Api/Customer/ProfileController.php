<?php

namespace App\Http\Controllers\Api\Customer;

use App\Http\Controllers\Controller;
use App\Http\Resources\UserResource;
use App\Models\AuditLog;
use App\Models\User;
use App\Support\ApiResponse;
use App\Support\PhoneNumber;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;

/** Profil pelanggan yang sedang login. */
class ProfileController extends Controller
{
    public function show(Request $request): JsonResponse
    {
        return ApiResponse::success(new UserResource($request->user()));
    }

    /** Ubah nama, email, foto. Nomor WhatsApp adalah identitas terverifikasi, tidak diubah dari sini. */
    public function update(Request $request): JsonResponse
    {
        $user = $request->user();

        $data = $request->validate([
            'name' => 'nullable|string|min:3|max:100',
            'full_name' => 'nullable|string|min:3|max:100',
            'email' => 'nullable|email|max:100',
            'phone' => 'nullable|string',
            'avatar' => 'nullable|image|mimes:jpg,jpeg,png,webp|max:5120',
            'remove_avatar' => 'nullable|boolean',
        ]);

        if (! empty($data['phone']) && PhoneNumber::normalize($data['phone']) !== PhoneNumber::normalize((string) $user->phone)) {
            return ApiResponse::error('Nomor WhatsApp tidak dapat diubah dari sini karena dipakai untuk verifikasi.', 422);
        }

        $newName = $data['full_name'] ?? $data['name'] ?? null;
        if ($newName) {
            $user->full_name = trim($newName);
        }

        if (! empty($data['email'])) {
            $email = strtolower($data['email']);
            if (User::where('email', $email)->where('user_id', '!=', $user->user_id)->exists()) {
                return ApiResponse::error('Email sudah dipakai akun lain.', 422);
            }
            $user->email = $email;
        }

        if ($request->hasFile('avatar')) {
            $this->deleteStoredAvatar($user);
            $user->avatar_url = $request->file('avatar')->store('avatars', 'public');
        } elseif ($request->boolean('remove_avatar')) {
            // "Hapus Foto" di aplikasi: kembali ke avatar inisial.
            $this->deleteStoredAvatar($user);
            $user->avatar_url = null;
        }

        $user->save();

        AuditLog::record(
            action: 'PROFILE_UPDATE',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Customer update profil: {$user->full_name}",
            actorType: 'customer',
            userId: $user->user_id
        );

        return ApiResponse::success(new UserResource($user->fresh()), 'Profil berhasil diperbarui.');
    }

    /** Hapus file foto lama dari storage (foto dari URL luar, mis. Google, tidak disentuh). */
    private function deleteStoredAvatar(User $user): void
    {
        $path = (string) $user->avatar_url;
        if ($path !== '' && ! preg_match('#^(https?://|assets/)#i', $path)) {
            Storage::disk('public')->delete($path);
        }
    }
}
