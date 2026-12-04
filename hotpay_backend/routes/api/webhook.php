<?php

use App\Http\Controllers\Api\Webhook\MidtransController;
use Illuminate\Support\Facades\Route;

/*
| Webhook Midtrans (publik; keabsahan dijamin oleh signature_key dan nominal tagihan).
*/

Route::post('/payments/callback', [MidtransController::class, 'handleCallback']);
Route::post('/midtrans/notification', [MidtransController::class, 'handleCallback']);
