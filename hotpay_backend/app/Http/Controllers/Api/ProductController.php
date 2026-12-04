<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Resources\ProductResource;
use App\Models\Machine;
use App\Models\Product;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ProductController extends Controller
{
    /** Katalog dari database; stok dihitung dari slot mesin yang dipilih (default: mesin pertama). */
    public function index(Request $request): JsonResponse
    {
        $machineId = $request->query('machine_id') ?? Machine::orderBy('machine_id')->value('machine_id');
        $category = $request->query('category');

        $query = Product::where('is_active', true)
            ->with(['slots' => fn ($q) => $q->when($machineId, fn ($s) => $s->where('machine_id', $machineId))]);

        if (! empty($category) && $category !== 'Semua') {
            $query->where('category', $category);
        }

        return ApiResponse::success(ProductResource::collection($query->orderBy('product_id')->get()), 'Katalog makanan.');
    }

    public function show(int $id): JsonResponse
    {
        $product = Product::with('slots')->where('is_active', true)->find($id);

        return $product
            ? ApiResponse::success(new ProductResource($product))
            : ApiResponse::error('Makanan tidak ditemukan.', 404);
    }
}
