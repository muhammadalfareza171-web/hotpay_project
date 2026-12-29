<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// Menyelesaikan proses mesin yang tertahan. Jalankan penjadwal: php artisan schedule:work
Schedule::command('hotpay:advance-processes')->everyMinute()->withoutOverlapping();
Schedule::command('hotpay:sync-machine-status')->everyMinute()->withoutOverlapping();
Schedule::command('operator:stock-digest')->dailyAt('08:00')->withoutOverlapping();
