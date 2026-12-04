<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class StockMovement extends Model
{
    use HasFactory;

    protected $table = 'stock_movements';
    protected $primaryKey = 'movement_id';
    public $timestamps = false; // created_at only

    protected $fillable = [
        'slot_id',
        'transaction_id',
        'user_id',
        'movement_type',
        'qty_change',
        'stock_before',
        'stock_after',
        'note',
        'created_at',
    ];

    protected $casts = [
        'qty_change' => 'integer',
        'stock_before' => 'integer',
        'stock_after' => 'integer',
        'created_at' => 'datetime',
    ];

    public function slot()
    {
        return $this->belongsTo(MachineSlot::class, 'slot_id', 'slot_id');
    }

    public function transaction()
    {
        return $this->belongsTo(Transaction::class, 'transaction_id', 'transaction_id');
    }

    public function user()
    {
        return $this->belongsTo(User::class, 'user_id', 'user_id');
    }
}
