<?php

return [
    /*
    |--------------------------------------------------------------------------
    | HotPay Vending Machine Hardware IoT Configuration
    |--------------------------------------------------------------------------
    |
    | Configuration for communicating with the physical vending machine
    | controller (e.g. ESP32, Arduino, Raspberry Pi) to trigger heating
    | and product dispensing cycles.
    |
    */

    'trigger_url' => env('HARDWARE_TRIGGER_URL', null),
    'api_key' => env('HARDWARE_API_KEY'),

    // Default durations in seconds
    'default_heating_duration_sec' => 60,
    'default_dispense_duration_sec' => 15,

    /*
    | Kemajuan proses otomatis dari server.
    | Saat mesin fisik TIDAK terhubung (tidak ada heartbeat dalam `alive_window_seconds`),
    | status proses dimajukan oleh server berdasarkan waktu: heating -> ready_for_pickup -> completed.
    | Tanpa ini, pesanan tertahan selamanya di "heating" (progres aplikasi macet di 95%).
    | Bawaan: aktif di luar production. Di production isi HARDWARE_AUTO_PROGRESS=true bila perlu.
    | Mesin yang aktif mengirim heartbeat SELALU dikendalikan oleh mesin itu sendiri.
    */
    'auto_progress' => (bool) env('HARDWARE_AUTO_PROGRESS', env('APP_ENV', 'production') !== 'production'),
    'alive_window_seconds' => (int) env('HARDWARE_ALIVE_WINDOW_SEC', 120),

    /*
    | Status online mesin (lihat App\Models\Machine::connection()).
    |  - LIVE      : mesin fisik mengirim sinyal (heartbeat / polling perintah / lapor status) dalam
    |                `alive_window_seconds`.
    |  - SIMULASI  : tanpa mesin fisik (pengembangan), mesin dianggap online agar aplikasi bisa diuji.
    |                Bawaan: aktif di luar production, SELALU mati di production.
    |  - require_online: tolak checkout bila mesin offline (bawaan: aktif di production),
    |                supaya pelanggan tidak membayar untuk mesin yang tidak bisa memasak.
    */
    'simulate_online' => (bool) env('MACHINE_SIMULATE_ONLINE', env('APP_ENV', 'production') !== 'production'),
    'require_online' => (bool) env('MACHINE_REQUIRE_ONLINE', env('APP_ENV', 'production') === 'production'),
    // Lama makanan dianggap menunggu diambil sebelum otomatis ditandai selesai (detik).
    'pickup_grace_sec' => (int) env('HARDWARE_PICKUP_GRACE_SEC', 30),
];
