<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('transactions') && ! Schema::hasColumn('transactions', 'guest_token')) {
            Schema::table('transactions', function (Blueprint $t) {
                $t->string('guest_token', 64)->nullable()->after('user_id')->index();
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('transactions') && Schema::hasColumn('transactions', 'guest_token')) {
            Schema::table('transactions', function (Blueprint $t) {
                $t->dropColumn('guest_token');
            });
        }
    }
};
