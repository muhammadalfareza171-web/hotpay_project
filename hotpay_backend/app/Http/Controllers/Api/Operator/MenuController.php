<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\Product;
use App\Services\Operator\MenuService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Tambah / ubah / kelola katalog menu (KF07). Dilindungi auth:sanctum + role:operator. */
class MenuController extends Controller
{
    public function __construct(protected MenuService $menu)
    {
    }

    public function index(): JsonResponse
    {
        $products = Product::with('slots')->orderBy('product_id')->get()->map(function (Product $p) {
            $slot = $p->slots->first();

            return [
                'product_id' => $p->product_id,
                'product_name' => $p->product_name,
                'category' => $p->category,
                'description' => $p->description,
                'price' => (int) round((float) $p->price),
                'image_url' => PublicUrl::make($p->image_url),
                'prep_time_sec' => (int) $p->prep_time_sec,
                'portion_size' => $p->portion_size,
                'is_active' => (bool) $p->is_active,
                'slot_id' => $slot?->slot_id,
                'slot_code' => $slot?->slot_code,
                'stock_qty' => (int) $p->slots->sum('stock_qty'),
            ];
        })->values();

        return ApiResponse::success($products, 'Daftar semua menu.');
    }

    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'product_name' => 'required|string|max:100',
            'category' => 'nullable|string|max:50',
            'description' => 'nullable|string|max:1000',
            'price' => 'required|numeric|min:1|max:10000000',
            'slot_id' => 'required|integer|exists:machine_slots,slot_id',
            'prep_time_sec' => 'nullable|integer|min:0|max:3600',
            'portion_size' => 'nullable|string|max:80',
            'target_temp' => 'nullable|integer|min:30|max:120',
            'capacity' => 'nullable|integer|min:1|max:1000',
            'low_stock_threshold' => 'nullable|integer|min:0|max:1000',
            'is_active' => 'nullable|boolean',
            'image' => 'nullable|image|mimes:jpg,jpeg,png,webp|max:5120',
        ]);

        $product = $this->menu->create($request->user(), $data, $request->file('image'));

        return ApiResponse::success(['product_id' => $product->product_id], 'Menu baru berhasil ditambahkan.', 201);
    }

    public function update(Request $request, int $productId): JsonResponse
    {
        $data = $request->validate([
            'product_name' => 'required|string|max:100',
            'category' => 'nullable|string|max:50',
            'description' => 'nullable|string|max:1000',
            'price' => 'required|numeric|min:1|max:10000000',
            'slot_id' => 'nullable|integer|exists:machine_slots,slot_id',
            'prep_time_sec' => 'nullable|integer|min:0|max:3600',
            'portion_size' => 'nullable|string|max:80',
            'capacity' => 'nullable|integer|min:1|max:1000',
            'low_stock_threshold' => 'nullable|integer|min:0|max:1000',
            'target_temp' => 'nullable|integer|min:30|max:120',
            'is_active' => 'nullable|boolean',
            'image' => 'nullable|image|mimes:jpg,jpeg,png,webp|max:5120',
        ]);

        $product = Product::findOrFail($productId);

        $this->menu->update($request->user(), $product, $data, $request->file('image'));

        return ApiResponse::success(null, 'Menu berhasil diperbarui.');
    }

    public function destroy(Request $request, int $productId): JsonResponse
    {
        $product = Product::find($productId);
        if (! $product) {
            return ApiResponse::error('Menu tidak ditemukan.', 404);
        }

        $deleted = $this->menu->deleteOrDeactivate($request->user(), $product);

        return ApiResponse::success(
            ['product_id' => $productId, 'deleted' => $deleted],
            $deleted ? 'Menu berhasil dihapus.' : 'Menu dinonaktifkan karena sudah memiliki riwayat transaksi.'
        );
    }
}
