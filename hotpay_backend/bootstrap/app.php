<?php

use App\Exceptions\ApiException;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Database\QueryException;
use Illuminate\Http\Request;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->alias([
            'role' => \App\Http\Middleware\RoleMiddleware::class,
            'hardware' => \App\Http\Middleware\HardwareAuthMiddleware::class,
            'customer.optional' => \App\Http\Middleware\CustomerOrGuestMiddleware::class,
        ]);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        // Gagal aturan bisnis (stok habis, kapasitas penuh, dst.) bukan bug server.
        $exceptions->dontReport(ApiException::class);

        // Jangan pernah membocorkan SQL mentah ke aplikasi pelanggan (sebelumnya tampil di layar QRIS).
        // Kolom/tabel hilang (42S22 / 42S02) hampir selalu berarti migration belum dijalankan.
        $exceptions->render(function (QueryException $e, Request $request) {
            if (! ($request->is('api/*') || $request->expectsJson())) {
                return null; // biarkan halaman error bawaan Laravel
            }

            $sqlState = (string) ($e->errorInfo[0] ?? $e->getCode());
            $schemaMismatch = in_array($sqlState, ['42S22', '42S02', '42703', '42P01'], true);

            $payload = [
                'status' => 'error',
                'message' => $schemaMismatch
                    ? 'Struktur database server belum diperbarui. Hubungi operator / admin sistem.'
                    : 'Terjadi gangguan pada database server. Silakan coba lagi.',
            ];
            if (config('app.debug')) {
                $payload['debug'] = $schemaMismatch
                    ? 'Jalankan: php artisan migrate  (detail: ' . $e->getMessage() . ')'
                    : $e->getMessage();
            }

            return response()->json($payload, 500);
        });

        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*') || $request->expectsJson(),
        );
    })->create();
