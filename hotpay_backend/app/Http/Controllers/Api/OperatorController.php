<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\AuditLog;
use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Models\StockMovement;
use App\Models\Transaction;
use App\Services\Reports\RevenueReport;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/** Semua rute di controller ini dilindungi auth:sanctum + role:operator (lihat routes/api.php). */
class OperatorController extends Controller
{
    /** Slot yang kosong atau di bawah/sama dengan ambang stok rendah. */
    public function getAlerts(): JsonResponse
    {
        $rows = DB::table('machine_slots')
            ->join('products', 'machine_slots.product_id', '=', 'products.product_id')
            ->join('machines', 'machine_slots.machine_id', '=', 'machines.machine_id')
            ->whereColumn('machine_slots.stock_qty', '<=', 'machine_slots.low_stock_threshold')
            ->orderBy('machine_slots.stock_qty')
            ->select(
                'machine_slots.slot_id',
                'machine_slots.slot_code',
                'machine_slots.stock_qty',
                'machine_slots.max_capacity as capacity',
                'machine_slots.low_stock_threshold',
                'machine_slots.temperature',
                'products.product_id',
                'products.product_name',
                'products.image_url',
                'machines.machine_code',
                'machines.location'
            )
            ->get()
            ->map(function ($r) {
                $r->image_url = PublicUrl::make($r->image_url);
                $r->is_out_of_stock = (int) $r->stock_qty === 0;
                return $r;
            });

        return ApiResponse::success($rows, 'Data peringatan stok.');
    }

    public function quickRestock(Request $request): JsonResponse
    {
        $data = $request->validate([
            'slot_id' => 'required|integer',
            'added_qty' => 'required|integer|min:1|max:1000',
        ]);

        $userId = $request->user()->user_id;
        $error = null;
        $result = null;

        DB::transaction(function () use ($data, $userId, &$error, &$result) {
            $slot = MachineSlot::whereKey($data['slot_id'])->lockForUpdate()->first();

            if (! $slot) {
                $error = ['Slot tidak ditemukan.', 404];
                return;
            }

            $before = (int) $slot->stock_qty;
            $after = $before + (int) $data['added_qty'];

            if ($after > (int) $slot->max_capacity) {
                $error = ["Stok melebihi kapasitas maksimal slot ({$slot->max_capacity}). Sisa ruang: " . ($slot->max_capacity - $before) . '.', 422];
                return;
            }

            $slot->update(['stock_qty' => $after, 'updated_at' => now()]);

            StockMovement::create([
                'slot_id' => $slot->slot_id,
                'user_id' => $userId,
                'movement_type' => 'restock',
                'qty_change' => $data['added_qty'],
                'stock_before' => $before,
                'stock_after' => $after,
                'note' => 'Restok dari aplikasi operator',
                'created_at' => now(),
            ]);

            AuditLog::record(
                action: 'STOCK_RESTOCK',
                entityType: 'machine_slot',
                entityId: $slot->slot_id,
                description: "Restok slot {$slot->slot_code}: +{$data['added_qty']} (total {$after})",
                actorType: 'operator',
                userId: $userId
            );

            $result = ['slot_id' => $slot->slot_id, 'slot_code' => $slot->slot_code, 'stock_qty' => $after, 'capacity' => (int) $slot->max_capacity];
        });

        if ($error) {
            return ApiResponse::error($error[0], $error[1]);
        }

        return ApiResponse::success($result, 'Restok berhasil disimpan.');
    }

    /** Semua slot (termasuk yang kosong) untuk memilih posisi saat menambah menu. */
    public function getSlots(): JsonResponse
    {
        $slots = MachineSlot::with('product:product_id,product_name')
            ->orderBy('machine_id')->orderBy('slot_code')->get()
            ->map(fn (MachineSlot $s) => [
                'slot_id' => $s->slot_id,
                'slot_code' => $s->slot_code,
                'machine_id' => $s->machine_id,
                'product_id' => $s->product_id,
                'product_name' => $s->product?->product_name,
                'stock_qty' => (int) $s->stock_qty,
                'capacity' => (int) $s->max_capacity,
                'is_empty' => $s->product_id === null,
            ]);

        return ApiResponse::success($slots);
    }

    public function getInventory(): JsonResponse
    {
        $slots = DB::table('machine_slots')
            ->join('products', 'machine_slots.product_id', '=', 'products.product_id')
            ->orderBy('machine_slots.slot_code')
            ->select(
                'products.product_id',
                'products.product_name',
                'products.category',
                'products.price',
                'products.description',
                'products.image_url',
                'products.is_active',
                'machine_slots.slot_id',
                'machine_slots.slot_code',
                'machine_slots.stock_qty',
                'machine_slots.max_capacity as capacity',
                'machine_slots.low_stock_threshold',
                'machine_slots.temperature'
            )
            ->get();

        $catalog = $slots->map(function ($r) {
            $r->image_url = PublicUrl::make($r->image_url);
            $r->price = (int) round($r->price);
            $r->is_active = (bool) $r->is_active;
            $r->status = (int) $r->stock_qty === 0 ? 'habis' : ((int) $r->stock_qty <= (int) $r->low_stock_threshold ? 'hampir_habis' : 'aman');
            return $r;
        })->values();

        return ApiResponse::success([
            'stats' => [
                'total_variants' => Product::where('is_active', true)->count(),
                'total_stock' => (int) MachineSlot::sum('stock_qty'),
                'max_stock' => (int) MachineSlot::sum('max_capacity'),
                'almost_empty' => $catalog->where('status', 'hampir_habis')->count(),
                'out_of_stock' => $catalog->where('status', 'habis')->count(),
            ],
            'catalog' => $catalog,
        ]);
    }

    public function getRevenue(): JsonResponse
    {
        $recent = Transaction::with(['items.product', 'machine'])
            ->whereIn('status', RevenueReport::PAID_STATUSES)
            ->latest('paid_at')
            ->limit(20)
            ->get()
            ->map(fn (Transaction $t) => [
                'order_code' => $t->order_code,
                'total_amount' => (int) round((float) $t->total_amount),
                'paid_at' => $t->paid_at?->toIso8601String(),
                'status' => $t->status,
                'machine_code' => $t->machine?->machine_code,
                'items' => $t->items->map(fn ($i) => ($i->product?->product_name ?? 'Menu') . ' x' . $i->quantity)->values(),
            ]);

        return ApiResponse::success([
            'summary' => RevenueReport::summary(),
            'trends' => RevenueReport::trends(),
            'top_products' => RevenueReport::topProducts()->map(function ($p) {
                $p->image_url = PublicUrl::make($p->image_url);
                $p->price = (int) round($p->price);
                $p->total_sold = (int) $p->total_sold;
                $p->total_revenue = (int) round($p->total_revenue);
                return $p;
            })->values(),
            'recent_transactions' => $recent,
        ]);
    }

    public function addProduct(Request $request): JsonResponse
    {
        $data = $request->validate([
            'product_name' => 'required|string|max:100',
            'category' => 'nullable|string|max:50',
            'description' => 'nullable|string|max:1000',
            'price' => 'required|numeric|min:0|max:10000000',
            'slot_id' => 'required|integer|exists:machine_slots,slot_id',
            'prep_time_sec' => 'nullable|integer|min:0|max:3600',
            'portion_size' => 'nullable|string|max:80',
            'target_temp' => 'nullable|integer|min:30|max:120',
            'capacity' => 'nullable|integer|min:1|max:1000',
            'low_stock_threshold' => 'nullable|integer|min:0|max:1000',
            'is_active' => 'nullable|boolean',
            'image' => 'nullable|image|max:2048',
        ]);

        $userId = $request->user()->user_id;
        $product = null;

        DB::transaction(function () use ($request, $data, $userId, &$product) {
            $imagePath = $request->hasFile('image') ? $request->file('image')->store('products', 'public') : null;

            $product = Product::create([
                'product_name' => $data['product_name'],
                'category' => $data['category'] ?? 'Makanan Berat',
                'description' => $data['description'] ?? null,
                'full_description' => $data['description'] ?? null,
                'price' => $data['price'],
                'image_url' => $imagePath,
                'prep_time_sec' => $data['prep_time_sec'] ?? 180,
                'portion_size' => $data['portion_size'] ?? null,
                'is_active' => $data['is_active'] ?? true,
            ]);

            $slot = MachineSlot::whereKey($data['slot_id'])->lockForUpdate()->first();
            $before = (int) $slot->stock_qty;

            $slot->update([
                'product_id' => $product->product_id,
                'temperature' => $data['target_temp'] ?? 85,
                'stock_qty' => 0,
                'max_capacity' => $data['capacity'] ?? $slot->max_capacity,
                'low_stock_threshold' => $data['low_stock_threshold'] ?? $slot->low_stock_threshold,
                'updated_at' => now(),
            ]);

            if ($before > 0) {
                StockMovement::create([
                    'slot_id' => $slot->slot_id,
                    'user_id' => $userId,
                    'movement_type' => 'adjustment',
                    'qty_change' => -$before,
                    'stock_before' => $before,
                    'stock_after' => 0,
                    'note' => "Slot dialihkan ke menu baru: {$product->product_name}",
                    'created_at' => now(),
                ]);
            }

            AuditLog::record(
                action: 'PRODUCT_ADD',
                entityType: 'product',
                entityId: $product->product_id,
                description: "Menu baru: {$product->product_name} di slot {$slot->slot_code}",
                actorType: 'operator',
                userId: $userId
            );
        });

        return ApiResponse::success(['product_id' => $product->product_id], 'Menu baru berhasil ditambahkan.', 201);
    }

    public function updateProduct(Request $request, int $productId): JsonResponse
    {
        $data = $request->validate([
            'product_name' => 'required|string|max:100',
            'category' => 'nullable|string|max:50',
            'description' => 'nullable|string|max:1000',
            'price' => 'required|numeric|min:0|max:10000000',
            'slot_id' => 'nullable|integer|exists:machine_slots,slot_id',
            'capacity' => 'nullable|integer|min:1|max:1000',
            'low_stock_threshold' => 'nullable|integer|min:0|max:1000',
            'target_temp' => 'nullable|integer|min:30|max:120',
            'is_active' => 'nullable|boolean',
            'image' => 'nullable|image|max:2048',
        ]);

        $product = Product::findOrFail($productId);
        $userId = $request->user()->user_id;

        // Validasi kapasitas SEBELUM menulis apa pun, agar produk & slot tidak setengah tersimpan.
        if (! empty($data['slot_id']) && isset($data['capacity'])) {
            $currentStock = (int) MachineSlot::whereKey($data['slot_id'])->value('stock_qty');
            if ($data['capacity'] < $currentStock) {
                return ApiResponse::error("Kapasitas ({$data['capacity']}) tidak boleh di bawah stok saat ini ({$currentStock}).", 422);
            }
        }

        DB::transaction(function () use ($request, $data, $product, $userId) {
            $attrs = [
                'product_name' => $data['product_name'],
                'category' => $data['category'] ?? $product->category,
                'description' => $data['description'] ?? $product->description,
                'price' => $data['price'],
                'is_active' => $data['is_active'] ?? $product->is_active,
            ];
            if ($request->hasFile('image')) {
                $attrs['image_url'] = $request->file('image')->store('products', 'public');
            }
            $product->update($attrs);

            if (! empty($data['slot_id'])) {
                $slot = MachineSlot::whereKey($data['slot_id'])->lockForUpdate()->first();
                $slotUpdate = ['product_id' => $product->product_id, 'updated_at' => now()];

                if (isset($data['capacity'])) {
                    $slotUpdate['max_capacity'] = max((int) $data['capacity'], (int) $slot->stock_qty);
                }
                if (isset($data['low_stock_threshold'])) {
                    $slotUpdate['low_stock_threshold'] = $data['low_stock_threshold'];
                }
                if (isset($data['target_temp'])) {
                    $slotUpdate['temperature'] = $data['target_temp'];
                }
                $slot->update($slotUpdate);
            }

            AuditLog::record(
                action: 'PRODUCT_UPDATE',
                entityType: 'product',
                entityId: $product->product_id,
                description: "Menu diperbarui: {$product->product_name}",
                actorType: 'operator',
                userId: $userId
            );
        });

        return ApiResponse::success(null, 'Menu berhasil diperbarui.');
    }
}
