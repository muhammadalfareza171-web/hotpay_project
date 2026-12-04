<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class RoleMiddleware
{
    /**
     * Handle an incoming request.
     */
    public function handle(Request $request, Closure $next, string $role): Response
    {
        $user = $request->user();

        if (!$user) {
            return response()->json([
                'status' => 'error',
                'message' => 'Unauthenticated.',
            ], 401);
        }

        if ($user->role !== $role) {
            return response()->json([
                'status' => 'error',
                'message' => "Akses ditolak. Rute ini hanya untuk {$role}.",
            ], 403);
        }

        return $next($request);
    }
}
