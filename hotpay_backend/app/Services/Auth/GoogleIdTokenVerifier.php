<?php

namespace App\Services\Auth;

use Google\Client as GoogleClient;
use Illuminate\Support\Facades\Log;

/**
 * Memverifikasi Google ID Token di server: tanda tangan, iss, aud, dan exp.
 * Jangan pernah mempercayai nama/email yang dikirim aplikasi tanpa lewat verifikasi ini.
 *
 * "aud" token boleh salah satu dari GOOGLE_CLIENT_ID (Web) atau GOOGLE_CLIENT_IDS
 * (Android/iOS/Web tambahan, dipisah koma).
 */
class GoogleIdTokenVerifier
{
    /** @return list<string> */
    public function allowedClientIds(): array
    {
        $ids = array_merge(
            [(string) config('services.google.client_id')],
            (array) config('services.google.client_ids', [])
        );

        return array_values(array_unique(array_filter(array_map('trim', $ids))));
    }

    /** @return array<string, mixed>|null  klaim token (sub, email, email_verified, name, picture) atau null bila tidak valid */
    public function verify(string $idToken): ?array
    {
        $clientIds = $this->allowedClientIds();

        if ($clientIds === []) {
            Log::error('GOOGLE_CLIENT_ID belum diisi; login Google ditolak.');
            return null;
        }

        foreach ($clientIds as $clientId) {
            try {
                $payload = $this->verifyWith($clientId, $idToken);
            } catch (\Throwable $e) {
                Log::warning('Verifikasi ID Token Google gagal: ' . $e->getMessage());
                continue;
            }

            if (is_array($payload) && ! empty($payload['sub'])) {
                return $payload;
            }
        }

        return null;
    }

    /** Dipisah supaya bisa diganti saat testing. */
    protected function verifyWith(string $clientId, string $idToken): array|false
    {
        $client = new GoogleClient(['client_id' => $clientId]);

        return $client->verifyIdToken($idToken);
    }
}
