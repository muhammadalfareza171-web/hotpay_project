<?php

namespace App\Http\Controllers\Api\Shared;

use App\Http\Controllers\Controller;
use Illuminate\Support\Facades\Storage;
use Symfony\Component\HttpFoundation\BinaryFileResponse;

/**
 * Menyajikan gambar unggahan (foto profil, foto menu) dari storage/app/public.
 *
 * Kenapa lewat route, bukan /storage/...:
 *  - tidak bergantung pada symlink `php artisan storage:link` (sering lupa dijalankan);
 *  - berada di bawah /api/*, jadi ikut mendapat header CORS. Flutter Web (CanvasKit)
 *    gagal menampilkan gambar lintas-origin tanpa header ini.
 */
class MediaController extends Controller
{
    /** Hanya folder ini yang boleh diakses publik. */
    private const ALLOWED_DIRS = ['avatars', 'products', 'menu', 'drafts'];

    private const MIME = [
        'jpg' => 'image/jpeg',
        'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
    ];

    public function show(string $path): BinaryFileResponse
    {
        $path = ltrim(str_replace('\\', '/', $path), '/');
        $segments = explode('/', $path);

        // Tolak path traversal dan folder di luar daftar izin.
        abort_if(
            in_array('..', $segments, true) || in_array('.', $segments, true) || str_contains($path, "\0"),
            404
        );
        abort_unless(count($segments) >= 2 && in_array($segments[0], self::ALLOWED_DIRS, true), 404);

        $ext = strtolower(pathinfo($path, PATHINFO_EXTENSION));
        abort_unless(isset(self::MIME[$ext]), 404);

        $disk = Storage::disk('public');
        abort_unless($disk->exists($path), 404);

        return response()->file($disk->path($path), [
            'Content-Type' => self::MIME[$ext],
            'Cache-Control' => 'public, max-age=86400',
            'X-Content-Type-Options' => 'nosniff',
        ]);
    }
}
