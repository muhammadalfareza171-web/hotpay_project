<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Models\StockMovement;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Riwayat perubahan stok (penjualan, restock, penyesuaian). */
class StockMovementController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'slot_id' => 'nullable|integer|min:1',
            'type' => 'nullable|string|in:sale,restock,adjustment',
            'per_page' => 'nullable|integer|min:1|max:100',
        ]);

        $page = StockMovement::with(['slot.product', 'user'])
            ->when($data['slot_id'] ?? null, fn ($q, $v) => $q->where('slot_id', $v))
            ->when($data['type'] ?? null, fn ($q, $v) => $q->where('movement_type', $v))
            ->orderByDesc('created_at')
            ->orderByDesc('movement_id')
            ->paginate((int) ($data['per_page'] ?? 30));

        return ApiResponse::success([
            'movements' => $page->getCollection()->map(fn (StockMovement $m) => [
                'movement_id' => $m->movement_id,
                'type' => $m->movement_type,
                'slot_code' => $m->slot?->slot_code,
                'product' => $m->slot?->product?->product_name,
                'qty_change' => $m->qty_change,
                'stock_before' => $m->stock_before,
                'stock_after' => $m->stock_after,
                'note' => $m->note,
                'by' => $m->user?->full_name,
                'created_at' => $m->created_at?->toIso8601String(),
            ])->values(),
            'meta' => [
                'page' => $page->currentPage(),
                'per_page' => $page->perPage(),
                'total' => $page->total(),
                'last_page' => $page->lastPage(),
            ],
        ]);
    }
}
