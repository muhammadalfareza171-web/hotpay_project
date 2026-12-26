<?php

namespace App\Http\Resources;

/**
 * Mengubah path gambar di database menjadi URL yang bisa dijangkau klien.
 *  - "http(s)://..."  -> dipakai apa adanya
 *  - "assets/..."     -> aset yang dibundel di aplikasi Flutter, dipakai apa adanya
 *  - "menu/xx.jpg"    -> file di storage/app/public, disajikan lewat GET /api/media/{path}
 *                        (tidak butuh `php artisan storage:link`, dan memakai header CORS
 *                        sehingga gambar tampil juga di Flutter Web). URL dibuat dari host yang
 *                        dipakai klien (10.0.2.2:8000 di emulator Android, bukan "localhost").
 */
class PublicUrl
{
    public static function make(?string $path): ?string
    {
        if ($path === null || $path === '') {
            return null;
        }
        if (preg_match('#^(https?://|assets/)#i', $path)) {
            return $path;
        }

        $base = request()?->getSchemeAndHttpHost() ?: rtrim((string) config('app.url'), '/');

        return $base . '/api/media/' . ltrim($path, '/');
    }
}
