<?php

namespace App\Http\Middleware;

use App\Models\User;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Mengizinkan pelanggan login ATAU tamu (tanpa token) untuk pembelian dasar (KF12).
 * Token yang tidak valid ditolak 401; token non-customer (mis. operator) ditolak 403.
 */
class CustomerOrGuestMiddleware
{
    public function handle(Request $request, Closure $next): Response
    {
        $hasBearer = $request->bearerToken() !== null;
        $user = auth('sanctum')->user();

        if ($hasBearer && ! $user) {
            return response()->json([
                'status' => 'error',
                'message' => 'Unauthenticated.',
            ], 401);
        }

        if ($user) {
            if ($user->role !== User::ROLE_CUSTOMER) {
                return response()->json([
                    'status' => 'error',
                    'message' => 'Akses ditolak. Rute ini hanya untuk customer.',
                ], 403);
            }
            $request->setUserResolver(fn () => $user);
        }

        return $next($request);
    }
}
