<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class HardwareAuthMiddleware
{
    /**
     * Verifikasi kunci API perangkat vending (ESP32/Arduino/PLC).
     * Selalu wajib, termasuk saat APP_DEBUG=true.
     */
    public function handle(Request $request, Closure $next): Response
    {
        $expectedKey = (string) config('hardware.api_key');

        if ($expectedKey === '') {
            return response()->json([
                'status' => 'error',
                'message' => 'HARDWARE_API_KEY belum dikonfigurasi di server.',
            ], 503);
        }

        // Kunci hanya lewat header (query string tercatat di log akses).
        $receivedKey = (string) $request->header('X-Hardware-Key', '');

        if (! hash_equals($expectedKey, $receivedKey)) {
            return response()->json([
                'status' => 'error',
                'message' => 'Unauthorized hardware device key.',
            ], 401);
        }

        return $next($request);
    }
}
