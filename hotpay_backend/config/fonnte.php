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
];
