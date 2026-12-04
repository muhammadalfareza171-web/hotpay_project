<?php

namespace App\Models;

use App\Support\PhoneNumber;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

class User extends Authenticatable
{
    use HasApiTokens, HasFactory, Notifiable;

    protected $table = 'users';
    protected $primaryKey = 'user_id';
    public $timestamps = true;

    protected $fillable = [
        'full_name',
        'email',
        'phone',
        'google_id',
        'password_hash',
        'role',
        'is_active',
        'is_verified',
        'avatar_url',
    ];

    protected $hidden = [
        'password_hash',
    ];

    protected function casts(): array
    {
        return [
            'is_active' => 'boolean',
            'is_verified' => 'boolean',
            'created_at' => 'datetime',
            'updated_at' => 'datetime',
        ];
    }

    /**
     * Map password for Auth::attempt / Hash
     */
    public function getAuthPassword()
    {
        return $this->password_hash;
    }

    public const ROLE_CUSTOMER = 'customer';
    public const ROLE_OPERATOR = 'operator';

    public function scopeCustomers(Builder $query): Builder
    {
        return $query->where('role', self::ROLE_CUSTOMER);
    }

    public function scopeOperators(Builder $query): Builder
    {
        return $query->where('role', self::ROLE_OPERATOR);
    }

    /** Cocokkan nomor dalam format 62xxx / 08xxx / 8xxx / +62xxx. */
    public function scopeWithPhone(Builder $query, string $rawPhone): Builder
    {
        return $query->whereIn('phone', PhoneNumber::variants($rawPhone));
    }

    public function transactions()
    {
        return $this->hasMany(Transaction::class, 'user_id', 'user_id');
    }

    public function auditLogs()
    {
        return $this->hasMany(AuditLog::class, 'user_id', 'user_id');
    }

    public function notifications()
    {
        return $this->hasMany(Notification::class, 'user_id', 'user_id');
    }
}
