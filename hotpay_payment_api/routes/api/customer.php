<?php

use App\Http\Controllers\Api\Customer\OrderController;
use App\Http\Controllers\Api\Customer\PaymentController;
use App\Http\Controllers\Api\Customer\PaymentSimulationController;
use Illuminate\Support\Facades\Route;

/*
| Endpoint pembayaran sisi pelanggan / tamu.
| Token pelanggan (Sanctum) atau tamu dengan X-Guest-Token. Token operator ditolak (403).
*/

Route::middleware('customer.optional')->group(function () {
    // Checkout & transaksi (kompatibel dengan hotpay_app)
    Route::post('/transactions/validate', [OrderController::class, 'validateCheckout']);
    Route::post('/transactions', [OrderController::class, 'checkout']);
    Route::get('/transactions/{orderCode}', [OrderController::class, 'show']);
    Route::get('/transactions/{orderCode}/process-status', [OrderController::class, 'processStatus']);
    Route::post('/transactions/{orderCode}/cancel', [OrderController::class, 'cancel']);
    Route::post('/transactions/{orderCode}/acknowledge', [OrderController::class, 'acknowledge']);
    Route::post('/transactions/{orderCode}/email-receipt', [OrderController::class, 'emailReceipt'])
        ->middleware('throttle:6,1');

    // Endpoint khusus pembayaran (QRIS detail, force-sync Midtrans, Snap token)
    Route::post('/payments/snap', [PaymentController::class, 'createSnap']);
    Route::get('/payments/{orderCode}', [PaymentController::class, 'show']);
    Route::post('/payments/{orderCode}/sync', [PaymentController::class, 'sync']);

    // Simulasi pelunasan lokal (HANYA aktif di non-production & QR mock)
    Route::post('/payments/simulate-success/{orderCode}', [PaymentSimulationController::class, 'simulatePaymentSuccess']);
});

// Perlu login sebagai pelanggan (auth:sanctum + role:customer)
Route::middleware(['auth:sanctum', 'role:customer'])->group(function () {
    Route::get('/orders/history', [OrderController::class, 'history']);
    Route::get('/orders/active', [OrderController::class, 'active']);
});
