<?php

namespace App\Http\Controllers\Api\Shared;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\Product;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;

class SplashController extends Controller
{
    /** Data carousel layar pembuka, diambil dari produk aktif di database. */
    public function getCarouselData(): JsonResponse
    {
        $slides = Product::where('is_active', true)
            ->with('slots')
            ->orderByDesc('rating')
            ->orderBy('product_id')
            ->take(4)
            ->get()
            ->map(function (Product $p) {
                $temp = $p->slots->first()?->temperature;

                return [
                    'id' => $p->product_id,
                    'name' => $p->product_name,
                    'image_url' => PublicUrl::make($p->image_url),
                    'badge_primary' => ($temp ? $temp . '°C ' : '') . 'Freshly Cooked',
                    'badge_secondary' => $p->hygiene_spec ?: 'Higienis',
                    'price' => (int) round((float) $p->price),
                ];
            });

        return ApiResponse::success($slides, 'Data carousel.');
    }
}
