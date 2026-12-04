<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** Bentuk JSON sesuai model MenuItem di Flutter. Semua nilai berasal dari database. */
class ProductResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        $slots = $this->relationLoaded('slots') ? $this->slots->where('is_active', true) : collect();
        $availableFor = fn ($s) => max(0, (int) $s->stock_qty - (int) ($s->reserved_qty ?? 0));
        $stock = (int) $slots->sum($availableFor);
        $slot = $slots->sortByDesc($availableFor)->first();
        $temp = $slot?->temperature ? $slot->temperature . '°C' : null;

        $category = $this->category ?: 'Makanan Berat';

        return [
            'id' => (string) $this->product_id,
            'name' => $this->product_name,
            'category' => $category,
            'subCategory' => $this->sub_category ?: $category,
            'description' => $this->description ?? '',
            'fullDescription' => $this->full_description ?: ($this->description ?? ''),
            'price' => (int) round((float) $this->price),
            'availablePortions' => $stock,
            'rating' => (float) ($this->rating ?? 0),
            'temperature' => $temp,
            'isAvailable' => $stock > 0 && (bool) $this->is_active,
            'imageAsset' => PublicUrl::make($this->image_url),
            'portionWeight' => $this->portion_size,
            'cookTime' => $this->cook_time ?: ($this->prep_time_sec ? ceil($this->prep_time_sec / 60) . ' Menit Otomatis' : null),
            'hygieneSpec' => $this->hygiene_spec,
            'noticeText' => $this->notice_text,
            'slot_code' => $slot?->slot_code,
            'slot_id' => $slot?->slot_id,
            'is_in_stock' => $stock > 0,
        ];
    }
}
