<?php

use App\Http\Controllers\Api\Webhook\MidtransController;
use Illuminate\Support\Facades\Route;

/*
| Webhook notifikasi Midtrans (publik).
| Keabsahan dijamin oleh verifikasi SHA-512 signature_key dan pengecekan nominal tagihan.
*/

Route::post('/payments/callback', [MidtransController::class, 'handleCallback']);
Route::post('/midtrans/notification', [MidtransController::class, 'handleCallback']);
