<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Product extends Model
{
    use HasFactory;

    protected $table = 'products';
    protected $primaryKey = 'product_id';
    public $timestamps = true;

    protected $fillable = [
        'product_name',
        'category',
        'sub_category',
        'description',
        'full_description',
        'price',
        'image_url',
        'prep_time_sec',
        'cook_time',
        'portion_size',
        'rating',
        'hygiene_spec',
        'notice_text',
        'is_active',
    ];

    protected $casts = [
        'price' => 'decimal:2',
        'is_active' => 'boolean',
        'created_at' => 'datetime',
        'updated_at' => 'datetime',
    ];

    public function slots()
    {
        return $this->hasMany(MachineSlot::class, 'product_id', 'product_id');
    }

    public function transactionItems()
    {
        return $this->hasMany(TransactionItem::class, 'product_id', 'product_id');
    }
}
