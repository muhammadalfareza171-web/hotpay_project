<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** Draf menu baru (belum menjadi produk, belum memakai slot). */
class MenuDraft extends Model
{
    protected $table = 'menu_drafts';
    protected $primaryKey = 'draft_id';

    protected $fillable = [
        'user_id',
        'product_name',
        'category',
        'description',
        'price',
        'slot_id',
        'prep_time_sec',
        'portion_size',
        'target_temp',
        'capacity',
        'low_stock_threshold',
        'is_active',
        'image_path',
    ];

    protected $casts = [
        'is_active' => 'boolean',
    ];

    /** Kolom yang sama dengan input pembuatan menu (MenuController::store). */
    public function toMenuInput(): array
    {
        return array_filter([
            'product_name' => $this->product_name,
            'category' => $this->category,
            'description' => $this->description,
            'price' => $this->price !== null ? (float) $this->price : null,
            'slot_id' => $this->slot_id,
            'prep_time_sec' => $this->prep_time_sec,
            'portion_size' => $this->portion_size,
            'target_temp' => $this->target_temp,
            'capacity' => $this->capacity,
            'low_stock_threshold' => $this->low_stock_threshold,
            'is_active' => $this->is_active,
        ], fn ($v) => $v !== null && $v !== '');
    }
}
