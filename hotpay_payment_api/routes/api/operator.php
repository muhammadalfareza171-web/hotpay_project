<?php

use App\Http\Controllers\Api\Operator\PaymentIssueController;
use App\Http\Controllers\Api\Operator\PaymentMonitorController;
use Illuminate\Support\Facades\Route;

/*
| Pemantauan pembayaran & investigasi callback untuk operator.
| Wajib auth:sanctum + role:operator.
*/

Route::middleware(['auth:sanctum', 'role:operator'])->group(function () {
    Route::get('/payments/{orderCode}/callbacks', [PaymentMonitorController::class, 'callbacks']);

    Route::prefix('operator')->group(function () {
        Route::get('/payments', [PaymentMonitorController::class, 'index']);
        Route::get('/payments/issues', [PaymentIssueController::class, 'index']);
        Route::get('/payments/{orderCode}', [PaymentMonitorController::class, 'show']);
    });
});
