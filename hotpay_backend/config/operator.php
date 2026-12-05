<?php

return [
    /*
    | Target pendapatan yang ditampilkan di grafik "Tren Penjualan" dashboard operator.
    | Ubah lewat .env tanpa mengubah kode.
    */
    'revenue_targets' => [
        'daily' => (int) env('REVENUE_TARGET_DAILY', 550000),
        'weekly' => (int) env('REVENUE_TARGET_WEEKLY', 3500000),
        'monthly' => (int) env('REVENUE_TARGET_MONTHLY', 13500000),
    ],

    // Nama mitra pada sapaan dashboard ("Halo Siti! ... Mitra Dapur Rasa • Mukakuning"). Ubah lewat .env.
    'partner_name' => env('OPERATOR_PARTNER_NAME', 'Mitra Dapur Rasa'),

    // Lama penundaan peringatan stok kritis (menit) dan batas yang boleh diminta aplikasi.
    'snooze_minutes' => (int) env('OPERATOR_SNOOZE_MINUTES', 15),
    'snooze_max_minutes' => 240,

    // Klasifikasi status telemetri mesin pada kartu kios.
    'temperature_hot_min_c' => (int) env('MACHINE_TEMP_HOT_MIN_C', 60),
    'temperature_cold_max_c' => (int) env('MACHINE_TEMP_COLD_MAX_C', 30),
    'network_slow_ms' => (int) env('MACHINE_NETWORK_SLOW_MS', 300),
];
