<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Transaction extends Model
{
    use HasFactory;

    /** Status transaksi yang sudah dibayar: dihitung sebagai pesanan di riwayat pelanggan. */
    public const PAID_STATUSES = ['paid', 'processing', 'completed'];

    protected $table = 'transactions';
    protected $primaryKey = 'transaction_id';
    public $timestamps = true;

    protected $fillable = [
        'order_code',
        'machine_id',
        'user_id',
        'guest_token',
        'total_amount',
        'status',
        'created_at',
        'expired_at',
        'paid_at',
        'updated_at',
    ];

    protected $hidden = [
        'guest_token',
    ];

    protected $casts = [
        'total_amount' => 'decimal:2',
        'created_at' => 'datetime',
        'expired_at' => 'datetime',
        'paid_at' => 'datetime',
        'updated_at' => 'datetime',
    ];

    public function machine()
    {
        return $this->belongsTo(Machine::class, 'machine_id', 'machine_id');
    }

    public function user()
    {
        return $this->belongsTo(User::class, 'user_id', 'user_id');
    }

    public function items()
    {
        return $this->hasMany(TransactionItem::class, 'transaction_id', 'transaction_id');
    }

    public function payment()
    {
        return $this->hasOne(Payment::class, 'transaction_id', 'transaction_id');
    }

    public function process()
    {
        return $this->hasOne(MachineProcess::class, 'transaction_id', 'transaction_id');
    }

    public function stockMovements()
    {
        return $this->hasMany(StockMovement::class, 'transaction_id', 'transaction_id');
    }
}
