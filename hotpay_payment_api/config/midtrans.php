<?php

/*
|--------------------------------------------------------------------------
| Dua set key: Sandbox & Production, dipilih lewat MIDTRANS_MODE
|--------------------------------------------------------------------------
| MIDTRANS_MODE=sandbox     => memakai MIDTRANS_SANDBOX_*     (uang tidak nyata, bisa disimulasikan)
| MIDTRANS_MODE=production  => memakai MIDTRANS_PRODUCTION_*  (uang nyata)
|
| Kompatibel dengan format lama: bila key per-mode kosong, MIDTRANS_SERVER_KEY /
| MIDTRANS_CLIENT_KEY dipakai. Environment API tetap dideteksi dari prefix key
| (SB-Mid-server-... = sandbox) agar tidak terjadi "Unauthorized" karena salah endpoint.
*/
$mode = strtolower(trim((string) env('MIDTRANS_MODE', 'sandbox'))) === 'production' ? 'production' : 'sandbox';
$pick = fn (string $name) => trim((string) (env('MIDTRANS_' . strtoupper($mode) . '_' . $name) ?: env('MIDTRANS_' . $name, '')));

$serverKey = $pick('SERVER_KEY');
$isProduction = $serverKey !== ''
    ? ! str_starts_with($serverKey, 'SB-')
    : $mode === 'production';

return [
    'mode' => $mode,
    'server_key' => $serverKey,
    'client_key' => $pick('CLIENT_KEY'),

    // "Signature Secret Key" di dashboard Midtrans (Settings > Access Keys). Dipakai untuk
    // memverifikasi webhook. Bila kosong, Server Key dipakai sebagai cadangan.
    'signature_key' => $pick('SIGNATURE_KEY'),

    'merchant_id' => env('MIDTRANS_MERCHANT_ID', ''),
    'is_production' => $isProduction,

    // DEPRECATED: tidak lagi dipakai. Pelunasan lokal hanya untuk QR mock (payments.environment = 'mock');
    // QR sandbox dilunasi lewat Midtrans Simulator. Dibiarkan agar .env lama tidak error.
    'allow_simulation' => ! $isProduction && (bool) env('PAYMENT_ALLOW_SIMULATION', false),

    // Bila true (hanya non-production), kegagalan charge Midtrans diganti QR palsu.
    // Default false agar error asli Midtrans terlihat, bukan tertutup QR simulasi.
    'mock_fallback' => ! $isProduction && (bool) env('MIDTRANS_MOCK_FALLBACK', false),

    'is_sanitized' => true,
    'is_3ds' => true,

    'api_url' => $isProduction
        ? 'https://api.midtrans.com/v2'
        : 'https://api.sandbox.midtrans.com/v2',

    'snap_url' => $isProduction
        ? 'https://app.midtrans.com/snap/v1'
        : 'https://app.sandbox.midtrans.com/snap/v1',
];
