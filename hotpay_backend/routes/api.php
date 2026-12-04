<?php

/*
|--------------------------------------------------------------------------
| HotPay API (prefix /api, middleware group "api")
|--------------------------------------------------------------------------
| Rute dipisah per pengguna. Alamat (URL) setiap endpoint tidak berubah,
| sehingga aplikasi Flutter tetap kompatibel.
|
|   api/shared.php   Tanpa login   health, katalog menu, info mesin, carousel
|   api/customer.php Pelanggan     auth + OTP WhatsApp, profil, checkout, riwayat
|   api/operator.php Operator      auth:sanctum + role:operator (dashboard, stok, menu, laporan)
|   api/webhook.php  Gateway       callback Midtrans (dijaga signature_key)
|   api/device.php   Perangkat IoT header X-Hardware-Key
*/

require __DIR__ . '/api/shared.php';
require __DIR__ . '/api/customer.php';
require __DIR__ . '/api/operator.php';
require __DIR__ . '/api/webhook.php';
require __DIR__ . '/api/device.php';
