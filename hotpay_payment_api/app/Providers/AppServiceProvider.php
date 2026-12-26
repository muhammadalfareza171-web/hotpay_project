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
        // Pembatasan ringan untuk endpoint pembayaran agar aman dari spam.
        RateLimiter::for('payment-api', function (Request $request) {
            return Limit::perMinute(60)->by(($request->user()?->user_id ?? $request->ip()));
        });
    }
}
