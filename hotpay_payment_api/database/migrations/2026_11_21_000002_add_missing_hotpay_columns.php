<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Untuk database lama (dibuat manual): tambahkan kolom yang dipakai kode
 * tetapi mungkin belum ada. Tidak melakukan apa pun di database baru.
 */
return new class extends Migration
{
    /** @var array<string, array<string, callable(Blueprint): void>> */
    private function columns(): array
    {
        return [
            'users' => [
                'is_verified' => fn (Blueprint $t) => $t->boolean('is_verified')->default(false),
                'avatar_url' => fn (Blueprint $t) => $t->string('avatar_url')->nullable(),
            ],
            'machines' => [
                'temperature_c' => fn (Blueprint $t) => $t->smallInteger('temperature_c')->nullable(),
                'network_ms' => fn (Blueprint $t) => $t->unsignedInteger('network_ms')->nullable(),
                'last_seen_at' => fn (Blueprint $t) => $t->timestamp('last_seen_at')->nullable(),
            ],
            'products' => [
                'category' => fn (Blueprint $t) => $t->string('category', 50)->default('Makanan Berat'),
                'sub_category' => fn (Blueprint $t) => $t->string('sub_category', 100)->nullable(),
                'full_description' => fn (Blueprint $t) => $t->text('full_description')->nullable(),
                'rating' => fn (Blueprint $t) => $t->decimal('rating', 2, 1)->default(4.8),
                'temperature' => fn (Blueprint $t) => $t->string('temperature', 10)->default('85°C'),
                'portion_size' => fn (Blueprint $t) => $t->string('portion_size', 60)->nullable(),
                'cook_time' => fn (Blueprint $t) => $t->string('cook_time', 60)->nullable(),
                'hygiene_spec' => fn (Blueprint $t) => $t->string('hygiene_spec', 60)->nullable(),
                'notice_text' => fn (Blueprint $t) => $t->text('notice_text')->nullable(),
                'prep_time_sec' => fn (Blueprint $t) => $t->unsignedInteger('prep_time_sec')->default(180),
            ],
            'machine_slots' => [
                'temperature' => fn (Blueprint $t) => $t->unsignedSmallInteger('temperature')->default(85),
            ],
        ];
    }

    public function up(): void
    {
        foreach ($this->columns() as $table => $cols) {
            if (!Schema::hasTable($table)) {
                continue;
            }
            foreach ($cols as $name => $definition) {
                if (!Schema::hasColumn($table, $name)) {
                    Schema::table($table, fn (Blueprint $t) => $definition($t));

                    // Akun lama dianggap sudah terverifikasi agar tidak terkunci.
                    if ($table === 'users' && $name === 'is_verified') {
                        DB::table('users')->update(['is_verified' => true]);
                    }
                }
            }
        }
    }

    public function down(): void
    {
        // Sengaja kosong: kolom-kolom ini bagian dari skema inti.
    }
};
