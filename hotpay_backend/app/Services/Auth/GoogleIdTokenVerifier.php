<?php

namespace App\Services\Auth;

use Google\Client as GoogleClient;
use Illuminate\Support\Facades\Log;

/**
 * Memverifikasi Google ID Token di server: tanda tangan, iss, aud, dan exp.
 * Jangan pernah mempercayai nama/email yang dikirim aplikasi tanpa lewat verifikasi ini.
 */
class GoogleIdTokenVerifier
{
    /** @return array<string, mixed>|null  klaim token (sub, email, email_verified, name, picture) atau null bila tidak valid */
    public function verify(string $idToken): ?array
    {
        $clientId = (string) config('services.google.client_id');

        if ($clientId === '') {
            Log::error('GOOGLE_CLIENT_ID belum diisi; login Google ditolak.');
            return null;
        }

        try {
            // aud harus sama dengan Web Client ID (juga untuk app Android/iOS yang memakai serverClientId).
            $payload = (new GoogleClient(['client_id' => $clientId]))->verifyIdToken($idToken);
        } catch (\Throwable $e) {
            Log::warning('Verifikasi ID Token Google gagal: ' . $e->getMessage());
            return null;
        }

        return is_array($payload) && ! empty($payload['sub']) ? $payload : null;
    }
}
