<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class MachineSlot extends Model
{
    use HasFactory;

    protected $table = 'machine_slots';
    protected $primaryKey = 'slot_id';
    public $timestamps = false; // only updated_at in schema

    protected $fillable = [
        'machine_id',
        'product_id',
        'slot_code',
        'stock_qty',
        'max_capacity',
        'low_stock_threshold',
        'temperature',
        'is_active',
        'updated_at',
    ];

    protected $casts = [
        'stock_qty' => 'integer',
        'max_capacity' => 'integer',
        'low_stock_threshold' => 'integer',
        'is_active' => 'boolean',
        'updated_at' => 'datetime',
    ];

    // Accessor for backward compatibility with frontend/operator controller using 'capacity'
    public function getCapacityAttribute()
    {
        return $this->max_capacity;
    }

    public function machine()
    {
        return $this->belongsTo(Machine::class, 'machine_id', 'machine_id');
    }

    public function product()
    {
        return $this->belongsTo(Product::class, 'product_id', 'product_id');
    }

    /**
     * Jumlah porsi pada pesanan yang masih berjalan untuk slot ini: sudah dibayar tapi belum selesai,
     * atau tagihan QRIS yang belum kedaluwarsa. Mesin mengambil makanan berdasarkan slot_id,
     * jadi isi slot tidak boleh diganti/ditukar selama angka ini > 0.
     */
    public function activeOrderQty(): int
    {
        return (int) TransactionItem::query()
            ->where('slot_id', $this->slot_id)
            ->whereHas('transaction', function ($q) {
                $q->where(function ($w) {
                    $w->whereIn('status', ['paid', 'processing'])
                        ->orWhere(fn ($p) => $p->where('status', 'pending')->where('expired_at', '>', now()));
                });
            })
            ->sum('quantity');
    }

    public function stockMovements()
    {
        return $this->hasMany(StockMovement::class, 'slot_id', 'slot_id');
    }
}
