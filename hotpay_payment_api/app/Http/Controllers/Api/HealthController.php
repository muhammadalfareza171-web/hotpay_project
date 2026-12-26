<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\Payment\MidtransService;
use Illuminate\Http\JsonResponse;

class HealthController extends Controller
{
    public function __invoke(MidtransService $midtrans): JsonResponse
    {
        return response()->json([
            'service' => 'HotPay Payment API',
            'status' => 'healthy',
            'payment_environment' => $midtrans->environment(),
            'midtrans_configured' => $midtrans->hasValidCredentials(),
            'timestamp' => now()->toIso8601String(),
        ]);
    }
}
