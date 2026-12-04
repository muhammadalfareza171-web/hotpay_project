<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Models\AuditLog;
use App\Models\Product;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Aktif / nonaktifkan menu tanpa menghapus datanya. */
class ProductStatusController extends Controller
{
    public function toggle(Request $request, int $productId): JsonResponse
    {
        $data = $request->validate(['is_active' => 'nullable|boolean']);

        $product = Product::find($productId);
        if (! $product) {
            return ApiResponse::error('Menu tidak ditemukan.', 404);
        }

        $product->update(['is_active' => $data['is_active'] ?? ! $product->is_active]);

        AuditLog::record(
            action: $product->is_active ? 'PRODUCT_ACTIVATE' : 'PRODUCT_DEACTIVATE',
            entityType: 'product',
            entityId: $product->product_id,
            description: "Menu {$product->product_name} " . ($product->is_active ? 'diaktifkan' : 'dinonaktifkan'),
            actorType: 'operator',
            userId: $request->user()->user_id
        );

        return ApiResponse::success([
            'product_id' => $product->product_id,
            'product_name' => $product->product_name,
            'is_active' => (bool) $product->is_active,
        ], $product->is_active ? 'Menu diaktifkan.' : 'Menu dinonaktifkan.');
    }
}
