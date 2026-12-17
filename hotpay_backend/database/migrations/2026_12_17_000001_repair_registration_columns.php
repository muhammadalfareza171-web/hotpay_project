<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Lengkapi kolom yang dipakai registrasi pada database lama (dibuat manual).
 * Hanya menambah kolom yang belum ada; data lama tidak diubah atau dihapus.
 */
return new class extends Migration
{
    public function up(): void
    {
        $this->add('users', [
            'full_name' => ['string', 100], 'email' => ['string', 100], 'phone' => ['string', 20],
            'password_hash' => ['string', 255], 'google_id' => ['string', 255], 'avatar_url' => ['string', 255],
            'role' => ['string', 20, 'customer'], 'is_active' => ['boolean', null, true],
            'is_verified' => ['boolean', null, false],
            'created_at' => ['timestamp'], 'updated_at' => ['timestamp'],
        ]);
        $this->add('otps', [
            'phone' => ['string', 20], 'otp_code' => ['string', 10], 'request_id' => ['string', 255],
            'action' => ['string', 20, 'register'], 'status' => ['string', 20, 'pending'],
            'attempts' => ['unsignedTinyInteger', null, 0], 'expires_at' => ['timestamp'],
            'verified_at' => ['timestamp'], 'created_at' => ['timestamp'], 'updated_at' => ['timestamp'],
        ]);
        $this->add('audit_logs', [
            'user_id' => ['unsignedBigInteger'], 'actor_type' => ['string', 20, 'system'],
            'action' => ['string', 60], 'entity_type' => ['string', 40], 'entity_id' => ['unsignedBigInteger'],
            'description' => ['text'], 'ip_address' => ['string', 45], 'created_at' => ['timestamp'],
        ]);
    }

    public function down(): void
    {
        // Sengaja kosong agar data tidak hilang saat rollback.
    }

    private function add(string $table, array $columns): void
    {
        if (! Schema::hasTable($table)) {
            return;
        }
        foreach ($columns as $name => $spec) {
            if (Schema::hasColumn($table, $name)) {
                continue;
            }
            Schema::table($table, function (Blueprint $t) use ($name, $spec) {
                [$type, $length, $default] = array_pad($spec, 3, null);
                $column = $length ? $t->{$type}($name, $length) : $t->{$type}($name);
                $default === null ? $column->nullable() : $column->default($default);
            });
        }
    }
};
