<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('payments') && Schema::hasColumn('payments', 'gateway_reference')) {
            try {
                Schema::table('payments', function (Blueprint $table) {
                    $table->string('gateway_reference', 100)->nullable()->change();
                });
            } catch (\Throwable $e) {
                // Fallback direct SQL for MySQL
                DB::statement('ALTER TABLE payments MODIFY gateway_reference VARCHAR(100) NULL DEFAULT NULL');
            }
        }
    }

    public function down(): void
    {
        // Tetap nullable agar aman
    }
};
