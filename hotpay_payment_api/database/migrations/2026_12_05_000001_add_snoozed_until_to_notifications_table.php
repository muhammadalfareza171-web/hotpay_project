<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Tombol "Tunda 15 Menit" pada peringatan Stok Kritis: notifikasi yang ditunda tidak muncul di
 * badge / pop-up sampai `snoozed_until` terlewati (tetap tersimpan dan tampil di daftar notifikasi).
 */
return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('notifications') && ! Schema::hasColumn('notifications', 'snoozed_until')) {
            Schema::table('notifications', function (Blueprint $t) {
                $t->timestamp('snoozed_until')->nullable();
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('notifications') && Schema::hasColumn('notifications', 'snoozed_until')) {
            Schema::table('notifications', function (Blueprint $t) {
                $t->dropColumn('snoozed_until');
            });
        }
    }
};
