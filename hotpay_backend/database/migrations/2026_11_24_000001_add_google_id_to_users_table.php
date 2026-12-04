<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasColumn('users', 'google_id')) {
            Schema::table('users', function (Blueprint $t) {
                // "sub" dari Google: identitas tetap akun Google (email bisa berubah).
                $t->string('google_id', 64)->nullable()->unique()->after('phone');
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasColumn('users', 'google_id')) {
            Schema::table('users', function (Blueprint $t) {
                $t->dropUnique(['google_id']);
                $t->dropColumn('google_id');
            });
        }
    }
};
