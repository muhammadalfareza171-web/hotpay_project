<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Services\Operator\StockService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/** Stok, slot, dan peringatan stok rendah. Dilindungi auth:sanctum + role:operator. */
class InventoryController extends Controller
{
    public function __construct(protected StockService $stock)
    {
    }

    /** Slot yang kosong atau di bawah/sama dengan ambang stok rendah. */
    public function alerts(): JsonResponse
    {
        $rows = DB::table('machine_slots')
            ->join('products', 'machine_slots.product_id', '=', 'products.product_id')
            ->join('machines', 'machine_slots.machine_id', '=', 'machines.machine_id')
            ->where('machine_slots.is_active', true)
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

    public function restock(Request $request): JsonResponse
    {
        $data = $request->validate([
            'slot_id' => 'required|integer',
            'added_qty' => 'required|integer|min:1|max:1000',
        ]);

        $result = $this->stock->restock($request->user(), (int) $data['slot_id'], (int) $data['added_qty']);

        return ApiResponse::success($result, 'Restok berhasil disimpan.');
    }

    /** Perbarui stok slot secara langsung (KF08). */
    public function updateStock(Request $request, int $slotId): JsonResponse
    {
        $data = $request->validate([
            'stock_qty' => 'required|integer|min:0|max:1000',
            'note' => 'nullable|string|max:200',
        ]);

        $result = $this->stock->setStock(
            $request->user(),
            $slotId,
            (int) $data['stock_qty'],
            $data['note'] ?? null
        );

        return ApiResponse::success($result, 'Stok slot berhasil diperbarui.');
    }

    /** Atur posisi / konfigurasi tray/slot (KF08). */
    public function updateSlot(Request $request, int $slotId): JsonResponse
    {
        $data = $request->validate([
            'slot_code' => 'sometimes|required|string|max:10',
            'product_id' => 'sometimes|nullable|integer',
            'stock_qty' => 'sometimes|required|integer|min:0|max:1000',
            'max_capacity' => 'sometimes|required|integer|min:1|max:1000',
            'low_stock_threshold' => 'sometimes|required|integer|min:0|max:1000',
            'temperature' => 'sometimes|required|integer|min:30|max:120',
            'is_active' => 'sometimes|required|boolean',
        ]);

        $slot = $this->stock->updateSlot($request->user(), $slotId, $data);

        return ApiResponse::success([
            'slot_id' => $slot->slot_id,
            'slot_code' => $slot->slot_code,
            'machine_id' => $slot->machine_id,
            'product_id' => $slot->product_id,
            'product_name' => $slot->product?->product_name,
            'stock_qty' => (int) $slot->stock_qty,
            'capacity' => (int) $slot->max_capacity,
            'low_stock_threshold' => (int) $slot->low_stock_threshold,
            'temperature' => (int) $slot->temperature,
            'is_active' => (bool) $slot->is_active,
        ], 'Konfigurasi tray berhasil diperbarui.');
    }

    /** Tukar posisi dua tray/slot pada mesin yang sama (KF08). */
    public function swapSlots(Request $request): JsonResponse
    {
        $data = $request->validate([
            'slot_a_id' => 'required|integer|min:1',
            'slot_b_id' => 'required|integer|min:1',
        ]);

        $res = $this->stock->swapSlots($request->user(), (int) $data['slot_a_id'], (int) $data['slot_b_id']);

        return ApiResponse::success([
            'slot_a' => [
                'slot_id' => $res['slot_a']->slot_id,
                'slot_code' => $res['slot_a']->slot_code,
                'product_id' => $res['slot_a']->product_id,
                'product_name' => $res['slot_a']->product?->product_name,
                'stock_qty' => (int) $res['slot_a']->stock_qty,
            ],
            'slot_b' => [
                'slot_id' => $res['slot_b']->slot_id,
                'slot_code' => $res['slot_b']->slot_code,
                'product_id' => $res['slot_b']->product_id,
                'product_name' => $res['slot_b']->product?->product_name,
                'stock_qty' => (int) $res['slot_b']->stock_qty,
            ],
        ], 'Posisi tray berhasil ditukar.');
    }

    /** Semua slot (termasuk yang kosong) untuk memilih posisi saat menambah menu. */
    public function slots(): JsonResponse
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

    public function inventory(): JsonResponse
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

        $machine = Machine::orderBy('machine_id')->first();

        return ApiResponse::success([
            'machine' => $machine ? [
                'code' => $machine->machine_code,
                'name' => $machine->machine_name,
                'location' => $machine->location,
            ] : null,
            'stats' => [
                // Jumlah menu unik yang ada di katalog (sama dengan daftar kartu di aplikasi).
                'total_variants' => $catalog->pluck('product_id')->unique()->count(),
                'total_stock' => (int) MachineSlot::sum('stock_qty'),
                'max_stock' => (int) MachineSlot::sum('max_capacity'),
                'almost_empty' => $catalog->where('status', 'hampir_habis')->count(),
                'out_of_stock' => $catalog->where('status', 'habis')->count(),
            ],
            'catalog' => $catalog,
        ]);
    }
}
