<?php

use Illuminate\Support\Facades\Schedule;

// Tandai transaksi pending yang sudah lewat batas waktu jika perlu dijalankan berkala.
Schedule::call(function () {
    $expiredIds = \App\Models\Transaction::where('status', 'pending')
        ->whereNotNull('expired_at')
        ->where('expired_at', '<', now())
        ->pluck('transaction_id');

    if ($expiredIds->isNotEmpty()) {
        \App\Models\Transaction::whereIn('transaction_id', $expiredIds)
            ->update(['status' => 'expired']);

        \App\Models\Payment::whereIn('transaction_id', $expiredIds)
            ->where('status', 'pending')
            ->update(['status' => 'expired']);
    }
})->everyMinute()->name('expire-overdue-payments');
