<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * KF10: tandai kapan satu "episode" stok menipis/habis berakhir (stok kembali aman, slot
 * dikosongkan, dsb). Notifikasi yang sudah DIBACA operator tidak dibuat ulang selama episodenya
 * masih berlangsung, tetapi muncul lagi bila stok sempat aman lalu menipis kembali.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('notifications') && ! Schema::hasColumn('notifications', 'resolved_at')) {
            Schema::table('notifications', function (Blueprint $t) {
                $t->timestamp('resolved_at')->nullable();
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('notifications') && Schema::hasColumn('notifications', 'resolved_at')) {
            Schema::table('notifications', function (Blueprint $t) {
                $t->dropColumn('resolved_at');
            });
        }
    }
};
