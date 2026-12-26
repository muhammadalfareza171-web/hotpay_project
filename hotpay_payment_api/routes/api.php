<?php

/*
|--------------------------------------------------------------------------
| HotPay Payment API (prefix /api, middleware group "api")
|--------------------------------------------------------------------------
| Layanan API pembayaran terpisah dari aplikasi HotPay.
| Alamat (URL) endpoint utama identik dengan hotpay_backend agar aplikasi
| Flutter & webhook Midtrans tetap kompatibel 100%.
|
|   GET  /api/health       Status layanan & environment Midtrans
|   api/customer.php       Validasi, checkout QRIS, Snap, status, cancel, e-struk, simulasi, riwayat
|   api/webhook.php        Webhook notifikasi Midtrans (dijaga signature_key SHA-512)
|   api/operator.php       Pemantauan pembayaran, riwayat callback, dan isu refund (role:operator)
*/

use App\Http\Controllers\Api\HealthController;
use Illuminate\Support\Facades\Route;

Route::get('/health', HealthController::class);

require __DIR__ . '/api/customer.php';
require __DIR__ . '/api/webhook.php';
require __DIR__ . '/api/operator.php';
