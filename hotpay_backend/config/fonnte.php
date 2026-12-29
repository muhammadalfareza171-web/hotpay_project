<?php

return [
    /*
    |--------------------------------------------------------------------------
    | Fonnte WhatsApp Gateway Configuration
    |--------------------------------------------------------------------------
    |
    | Configuration for Fonnte (https://fonnte.com) WhatsApp API.
    | Used to deliver OTP verification codes and transaction receipts.
    |
    */

    'token' => env('FONNTE_TOKEN', ''),
    'api_url' => env('FONNTE_API_URL', 'https://api.fonnte.com/send'),

    // OTP duration in minutes
    'otp_expiry_minutes' => 5,
    // Digits of OTP (Flutter uses 4 digits)
    'otp_digits' => 4,

    // Peringatan stok menipis / habis ke WhatsApp operator (nomor diambil dari database).
    'operator_alerts' => [
        'enabled' => (bool) env('OPERATOR_WA_ALERTS', true),
        'cooldown_minutes' => (int) env('OPERATOR_WA_COOLDOWN_MINUTES', 120),
    ],
];
