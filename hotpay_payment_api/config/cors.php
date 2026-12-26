<?php

/*
|--------------------------------------------------------------------------
| CORS
|--------------------------------------------------------------------------
| Aplikasi Flutter Web berjalan di origin berbeda (mis. localhost:5000) dari API
| (127.0.0.1:8000). Autentikasi memakai Bearer token (bukan cookie), jadi
| supports_credentials = false dan origin boleh '*'. Di production, batasi dengan
| CORS_ALLOWED_ORIGINS=https://domain-anda.com,https://admin.domain-anda.com
*/

return [
    'paths' => ['api/*', 'sanctum/csrf-cookie'],

    'allowed_methods' => ['*'],

    'allowed_origins' => array_values(array_filter(array_map(
        'trim',
        explode(',', (string) env('CORS_ALLOWED_ORIGINS', '*'))
    ))),

    'allowed_origins_patterns' => [],

    // Termasuk header kustom X-Guest-Token (pembelian sebagai tamu, KF12).
    'allowed_headers' => ['*'],

    'exposed_headers' => ['Content-Disposition'],

    'max_age' => 0,

    'supports_credentials' => false,
];
