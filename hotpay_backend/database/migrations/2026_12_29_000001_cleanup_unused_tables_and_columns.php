<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Membersihkan tabel, view, trigger, dan kolom yang tidak digunakan oleh aplikasi HotPay,
 * serta memperbaiki inkonsistensi data lama agar database sinkron dengan kode.
 */
return new class extends Migration
{
    public function up(): void
    {
        $isMysql = DB::getDriverName() === 'mysql';

        if ($isMysql) {
            // Trigger ini duplikat dengan NotificationService dan membuat notifikasi "(slot kosong)" palsu.
            DB::statement('DROP TRIGGER IF EXISTS `trg_slot_stock_notify`');
            DB::statement('DROP VIEW IF EXISTS `v_daily_revenue`');
            DB::statement('DROP VIEW IF EXISTS `v_slot_stock_status`');
        }

        // Tabel bawaan Laravel yang tidak dipakai (reset sandi via OTP WA, tidak ada antrian/Queue job).
        foreach (['password_reset_tokens', 'jobs', 'job_batches', 'failed_jobs'] as $table) {
            Schema::dropIfExists($table);
        }

        // Kolom yang tidak pernah dipakai oleh kode.
        $this->dropColumnIfExists('users', 'foto');
        $this->dropColumnIfExists('products', 'temperature');
        $this->dropColumnIfExists('otps', 'request_id');

        // Normalisasi nomor HP yang tersimpan tanpa awalan 62/0 (mis. "82171577894" -> "6282171577894").
        if (Schema::hasTable('users')) {
            DB::table('users')
                ->whereNotNull('phone')
                ->where('phone', 'like', '8%')
                ->orderBy('user_id')
                ->each(function ($user) {
                    $normalized = '62' . ltrim((string) $user->phone, '+');
                    DB::table('users')->where('user_id', $user->user_id)->update(['phone' => $normalized]);
                });
        }

        // Lengkapi transactions.paid_at untuk pesanan completed lama yang paid_at-nya masih NULL.
        if (Schema::hasTable('transactions') && Schema::hasTable('payments')) {
            DB::table('transactions')
                ->whereIn('status', ['paid', 'processing', 'completed'])
                ->whereNull('paid_at')
                ->orderBy('transaction_id')
                ->each(function ($trx) {
                    $paidAt = DB::table('payments')
                        ->where('transaction_id', $trx->transaction_id)
                        ->where('status', 'paid')
                        ->value('paid_at');
                    if ($paidAt) {
                        DB::table('transactions')
                            ->where('transaction_id', $trx->transaction_id)
                            ->update(['paid_at' => $paidAt]);
                    }
                });
        }

        // Hapus notifikasi palsu akibat trigger lama pada slot yang sudah dikosongkan.
        if (Schema::hasTable('notifications')) {
            DB::table('notifications')
                ->where('title', 'Stok habis: (slot kosong)')
                ->delete();
        }
    }

    public function down(): void
    {
        // Sengaja tidak mengembalikan tabel/trigger yang sudah tidak dipakai aplikasi.
    }

    private function dropColumnIfExists(string $table, string $column): void
    {
        if (Schema::hasTable($table) && Schema::hasColumn($table, $column)) {
            Schema::table($table, fn (Blueprint $t) => $t->dropColumn($column));
        }
    }
};
