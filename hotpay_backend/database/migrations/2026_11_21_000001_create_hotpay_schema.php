<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Skema inti HotPay. Setiap tabel dibuat hanya jika belum ada, sehingga aman
 * dijalankan di database MySQL `hotpay` yang sebelumnya dibuat manual.
 * Kolom yang kurang pada tabel lama ditambahkan di migrasi berikutnya.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('users')) {
            Schema::create('users', function (Blueprint $t) {
                $t->id('user_id');
                $t->string('full_name', 100);
                $t->string('email', 100)->unique();
                $t->string('phone', 20)->nullable()->unique();
                $t->string('password_hash');
                $t->string('role', 20)->default('customer')->index(); // customer | operator | admin
                $t->boolean('is_active')->default(true);
                $t->boolean('is_verified')->default(false);
                $t->string('avatar_url')->nullable();
                $t->timestamps();
            });
        }

        if (!Schema::hasTable('machines')) {
            Schema::create('machines', function (Blueprint $t) {
                $t->id('machine_id');
                $t->string('machine_code', 30)->unique();
                $t->string('machine_name', 100);
                $t->string('location')->nullable();
                $t->string('status', 20)->default('online'); // online | offline | maintenance
                $t->smallInteger('temperature_c')->nullable();
                $t->unsignedInteger('network_ms')->nullable();
                $t->timestamp('last_seen_at')->nullable();
                $t->timestamp('created_at')->nullable();
            });
        }

        if (!Schema::hasTable('products')) {
            Schema::create('products', function (Blueprint $t) {
                $t->id('product_id');
                $t->string('product_name', 100);
                $t->string('category', 50)->default('Makanan Berat')->index();
                $t->string('sub_category', 100)->nullable();
                $t->string('description')->nullable();
                $t->text('full_description')->nullable();
                $t->decimal('price', 12, 2);
                $t->string('image_url')->nullable();
                $t->decimal('rating', 2, 1)->default(4.8);
                $t->string('temperature', 10)->default('85°C');
                $t->string('portion_size', 60)->nullable();
                $t->string('cook_time', 60)->nullable();
                $t->string('hygiene_spec', 60)->nullable();
                $t->text('notice_text')->nullable();
                $t->unsignedInteger('prep_time_sec')->default(180);
                $t->boolean('is_active')->default(true);
                $t->timestamps();
            });
        }

        if (!Schema::hasTable('machine_slots')) {
            Schema::create('machine_slots', function (Blueprint $t) {
                $t->id('slot_id');
                $t->unsignedBigInteger('machine_id')->index();
                $t->unsignedBigInteger('product_id')->nullable()->index();
                $t->string('slot_code', 10);
                $t->unsignedInteger('stock_qty')->default(0);
                $t->unsignedInteger('max_capacity')->default(10);
                $t->unsignedInteger('low_stock_threshold')->default(3);
                $t->unsignedSmallInteger('temperature')->default(85);
                $t->boolean('is_active')->default(true);
                $t->timestamp('updated_at')->nullable();
                $t->unique(['machine_id', 'slot_code']);
            });
        }

        if (!Schema::hasTable('transactions')) {
            Schema::create('transactions', function (Blueprint $t) {
                $t->id('transaction_id');
                $t->string('order_code', 40)->unique();
                $t->unsignedBigInteger('machine_id')->index();
                $t->unsignedBigInteger('user_id')->nullable()->index();
                $t->decimal('total_amount', 12, 2);
                $t->string('status', 20)->default('pending')->index(); // pending|paid|processing|completed|failed|cancelled|expired
                $t->timestamp('created_at')->nullable();
                $t->timestamp('expired_at')->nullable();
                $t->timestamp('paid_at')->nullable()->index();
                $t->timestamp('updated_at')->nullable();
            });
        }

        if (!Schema::hasTable('transaction_items')) {
            Schema::create('transaction_items', function (Blueprint $t) {
                $t->id('item_id');
                $t->unsignedBigInteger('transaction_id')->index();
                $t->unsignedBigInteger('product_id')->index();
                $t->unsignedBigInteger('slot_id')->nullable();
                $t->unsignedInteger('quantity');
                $t->decimal('unit_price', 12, 2);
                $t->decimal('subtotal', 12, 2);
            });
        }

        if (!Schema::hasTable('payments')) {
            Schema::create('payments', function (Blueprint $t) {
                $t->id('payment_id');
                $t->unsignedBigInteger('transaction_id')->index();
                $t->string('gateway_name', 30)->default('Midtrans');
                $t->string('gateway_reference')->nullable()->index();
                $t->string('payment_method', 30)->default('QRIS');
                $t->text('qris_payload')->nullable();
                $t->decimal('amount', 12, 2);
                $t->string('status', 20)->default('pending'); // pending|paid|cancelled|expired
                $t->timestamp('expires_at')->nullable();
                $t->timestamp('paid_at')->nullable();
                $t->timestamp('created_at')->nullable();
                $t->timestamp('updated_at')->nullable();
            });
        }

        if (!Schema::hasTable('payment_callbacks')) {
            Schema::create('payment_callbacks', function (Blueprint $t) {
                $t->id('callback_id');
                $t->unsignedBigInteger('payment_id')->nullable()->index();
                $t->string('gateway_reference')->nullable();
                $t->string('gateway_status', 30)->nullable();
                $t->json('payload')->nullable();
                $t->boolean('signature_valid')->default(false);
                $t->string('verification_status', 20)->nullable();
                $t->string('note')->nullable();
                $t->timestamp('received_at')->nullable();
                $t->timestamp('processed_at')->nullable();
            });
        }

        if (!Schema::hasTable('machine_processes')) {
            Schema::create('machine_processes', function (Blueprint $t) {
                $t->id('process_id');
                $t->unsignedBigInteger('transaction_id')->unique();
                $t->unsignedBigInteger('machine_id')->index();
                $t->string('status', 30)->default('queued')->index();
                $t->string('error_message')->nullable();
                $t->timestamp('queued_at')->nullable();
                $t->timestamp('heating_started_at')->nullable();
                $t->timestamp('dispensed_at')->nullable();
                $t->timestamp('completed_at')->nullable();
                $t->timestamp('updated_at')->nullable();
            });
        }

        if (!Schema::hasTable('stock_movements')) {
            Schema::create('stock_movements', function (Blueprint $t) {
                $t->id('movement_id');
                $t->unsignedBigInteger('slot_id')->index();
                $t->unsignedBigInteger('transaction_id')->nullable();
                $t->unsignedBigInteger('user_id')->nullable();
                $t->string('movement_type', 20); // sale | restock | adjustment
                $t->integer('qty_change');
                $t->integer('stock_before');
                $t->integer('stock_after');
                $t->string('note')->nullable();
                $t->timestamp('created_at')->nullable();
            });
        }

        if (!Schema::hasTable('notifications')) {
            Schema::create('notifications', function (Blueprint $t) {
                $t->id('notification_id');
                $t->unsignedBigInteger('user_id')->nullable()->index();
                $t->unsignedBigInteger('machine_id')->nullable();
                $t->unsignedBigInteger('slot_id')->nullable();
                $t->string('type', 30);
                $t->string('title');
                $t->text('message')->nullable();
                $t->boolean('is_read')->default(false);
                $t->timestamp('created_at')->nullable();
                $t->timestamp('read_at')->nullable();
            });
        }

        if (!Schema::hasTable('otps')) {
            Schema::create('otps', function (Blueprint $t) {
                $t->id('otp_id');
                $t->string('phone', 20)->index();
                $t->string('otp_code', 10);
                $t->string('request_id')->nullable();
                $t->string('action', 20)->default('register');
                $t->string('status', 20)->default('pending'); // pending|verified|expired|failed
                $t->unsignedTinyInteger('attempts')->default(0);
                $t->timestamp('expires_at');
                $t->timestamp('verified_at')->nullable();
                $t->timestamps();
            });
        }

        if (!Schema::hasTable('audit_logs')) {
            Schema::create('audit_logs', function (Blueprint $t) {
                $t->id('audit_id');
                $t->unsignedBigInteger('user_id')->nullable()->index();
                $t->string('actor_type', 20)->default('system');
                $t->string('action', 60)->index();
                $t->string('entity_type', 40);
                $t->unsignedBigInteger('entity_id')->nullable();
                $t->text('description')->nullable();
                $t->string('ip_address', 45)->nullable();
                $t->timestamp('created_at')->nullable();
            });
        }
    }

    public function down(): void
    {
        foreach ([
            'audit_logs', 'otps', 'notifications', 'stock_movements', 'machine_processes',
            'payment_callbacks', 'payments', 'transaction_items', 'transactions',
            'machine_slots', 'products', 'machines', 'users',
        ] as $table) {
            Schema::dropIfExists($table);
        }
    }
};
