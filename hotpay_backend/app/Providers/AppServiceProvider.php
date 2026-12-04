<?php

namespace App\Providers;

use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        //
    }

    public function boot(): void
    {
        // Login: 10x/menit (login pelanggan lalu operator = 2 percobaan) per (nomor|email + IP) untuk menahan tebak-tebakan kata sandi.
        RateLimiter::for('login', function (Request $request) {
            $id = strtolower((string) ($request->input('phone') ?? $request->input('email') ?? ''));
            return Limit::perMinute(10)->by($id . '|' . $request->ip());
        });

        // Kirim / verifikasi OTP: batasi per nomor dan per IP (menghemat kuota Fonnte).
        RateLimiter::for('otp', function (Request $request) {
            $phone = preg_replace('/\D/', '', (string) $request->input('phone', ''));
            return [
                Limit::perMinute(15)->by('otp-phone|' . $phone),
                Limit::perMinute(30)->by('otp-ip|' . $request->ip()),
            ];
        });
    }
}
