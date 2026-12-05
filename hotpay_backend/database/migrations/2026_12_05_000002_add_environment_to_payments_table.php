<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Mencatat "dunia" tempat QRIS dibuat: mock (tanpa kunci Midtrans), sandbox (kunci SB-...),
 * atau production. Nilai ini dikunci saat QR dibuat sehingga struk lama tetap benar
 * walaupun nanti .env dipindah ke production.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('payments') && ! Schema::hasColumn('payments', 'environment')) {
            Schema::table('payments', function (Blueprint $table) {
                $table->string('environment', 12)->default('sandbox')->after('payment_method');
            });

            // Data lama: referensi palsu = mock, sisanya dianggap sandbox (aplikasi belum pernah production).
            DB::table('payments')
                ->where(fn ($q) => $q->where('gateway_reference', 'like', 'MIDTRANS-MOCK-%')->orWhere('gateway_reference', 'like', 'SIM-%'))
                ->update(['environment' => 'mock']);
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('payments') && Schema::hasColumn('payments', 'environment')) {
            Schema::table('payments', function (Blueprint $table) {
                $table->dropColumn('environment');
            });
        }
    }
};
