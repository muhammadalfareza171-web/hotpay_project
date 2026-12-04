<?php

/*
|--------------------------------------------------------------------------
| Kontak bantuan pelanggan (layar Bantuan di aplikasi)
|--------------------------------------------------------------------------
| SUPPORT_WHATSAPP : nomor WhatsApp yang dihubungi pelanggan. Kosongkan untuk memakai
|                    nomor operator aktif pertama di database.
| SUPPORT_PHONE    : nomor telepon/hotline (tampil di kartu "Bebas Pulsa").
*/

return [
    'whatsapp' => env('SUPPORT_WHATSAPP'),
    'phone' => env('SUPPORT_PHONE'),
    // Cadangan terakhir bila tidak ada operator ber-nomor (nilai dari seeder).
    'fallback_phone' => env('OPERATOR_PHONE'),
    'email' => env('SUPPORT_EMAIL', 'support@hotpay.id'),

    // Operator dianggap "online" bila aplikasinya dipakai dalam rentang ini (menit).
    'online_window_minutes' => (int) env('SUPPORT_ONLINE_WINDOW_MINUTES', 15),
];
