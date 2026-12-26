<?php

use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    return response()->json([
        'service' => 'HotPay Payment API',
        'version' => '1.0.0',
        'health' => url('/api/health'),
        'docs' => 'Lihat README.md dan docs/API_PAYMENT_SPEC.md',
    ]);
});
