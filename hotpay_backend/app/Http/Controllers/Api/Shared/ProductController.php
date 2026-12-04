<?php

namespace App\Http\Controllers\Api\Shared;

use App\Http\Controllers\Controller;
use App\Http\Resources\ProductResource;
use App\Models\Machine;
use App\Models\Product;
use App\Models\TransactionItem;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ProductController extends Controller
{
    /** Katalog dari database; stok real-time dihitung dari slot mesin dikurangi reservasi pending aktif. */
    public function index(Request $request): JsonResponse
    {
        $machineId = $request->query('machine_id') ?? Machine::orderBy('machine_id')->value('machine_id');
        $category = $request->query('category');

        $query = Product::where('is_active', true)
            ->with(['slots' => fn ($q) => $q->when($machineId, fn ($s) => $s->where('machine_id', $machineId))]);

        if (! empty($category) && $category !== 'Semua') {
            $query->where('category', $category);
        }

        $products = $query->orderBy('product_id')->get();
        $this->attachReservedCounts($products);

        return ApiResponse::success(ProductResource::collection($products), 'Katalog makanan.');
    }

    public function show(int $id): JsonResponse
    {
        $product = Product::with('slots')->where('is_active', true)->find($id);
        if (! $product) {
            return ApiResponse::error('Makanan tidak ditemukan.', 404);
        }

        $this->attachReservedCounts(collect([$product]));

        return ApiResponse::success(new ProductResource($product));
    }

    /** @param \Illuminate\Support\Collection<int, Product> $products */
    private function attachReservedCounts($products): void
    {
        $slotIds = $products->flatMap(fn (Product $p) => $p->slots->pluck('slot_id'))->unique()->values();
        if ($slotIds->isEmpty()) {
            return;
        }

        $reservedBySlot = TransactionItem::query()
            ->whereIn('slot_id', $slotIds)
            ->whereHas('transaction', fn ($q) => $q->where('status', 'pending')->where('expired_at', '>', now()))
            ->selectRaw('slot_id, SUM(quantity) as reserved')
            ->groupBy('slot_id')
            ->pluck('reserved', 'slot_id');

        foreach ($products as $product) {
            foreach ($product->slots as $slot) {
                $slot->setAttribute('reserved_qty', (int) ($reservedBySlot[$slot->slot_id] ?? 0));
            }
        }
    }
}
