<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Throwable;

/** Pengaturan aplikasi kunci-nilai (tabel app_settings). */
class AppSetting extends Model
{
    protected $table = 'app_settings';
    protected $primaryKey = 'key';
    public $incrementing = false;
    protected $keyType = 'string';

    protected $fillable = ['key', 'value'];

    /** @var array<string, string|null>|null cache per-request */
    private static ?array $cache = null;

    /** Nilai pengaturan, atau [$default] bila belum diisi / tabel belum dimigrasi. */
    public static function get(string $key, ?string $default = null): ?string
    {
        if (self::$cache === null) {
            try {
                self::$cache = self::query()->pluck('value', 'key')->all();
            } catch (Throwable) {
                self::$cache = []; // tabel belum ada: pakai nilai bawaan
            }
        }

        $v = self::$cache[$key] ?? null;

        return $v === null ? $default : (string) $v;
    }

    public static function put(string $key, string $value): void
    {
        self::query()->updateOrCreate(['key' => $key], ['value' => $value]);
        self::$cache = null;
    }
}
