<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Draf menu baru milik operator. Draf TIDAK memakai slot mesin dan TIDAK tampil ke pelanggan;
 * baru menjadi produk sungguhan saat "diaktifkan" (publish). Tersimpan di server sehingga
 * bisa dilanjutkan dari perangkat mana pun.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('menu_drafts')) {
            return;
        }

        Schema::create('menu_drafts', function (Blueprint $t) {
            $t->id('draft_id');
            $t->unsignedBigInteger('user_id')->nullable()->index();
            $t->string('product_name', 100)->default('');
            $t->string('category', 50)->nullable();
            $t->string('description', 1000)->nullable();
            $t->decimal('price', 12, 2)->nullable();
            $t->unsignedBigInteger('slot_id')->nullable();
            $t->unsignedInteger('prep_time_sec')->nullable();
            $t->string('portion_size', 80)->nullable();
            $t->unsignedSmallInteger('target_temp')->nullable();
            $t->unsignedInteger('capacity')->nullable();
            $t->unsignedInteger('low_stock_threshold')->nullable();
            $t->boolean('is_active')->default(true);
            $t->string('image_path')->nullable();
            $t->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('menu_drafts');
    }
};
