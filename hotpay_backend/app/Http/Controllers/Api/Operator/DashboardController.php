<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Transaction;
use App\Services\Operator\NotificationService;
use App\Services\Reports\RevenueReport;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/** Ringkasan dashboard operator. Dilindungi auth:sanctum + role:operator. */
class DashboardController extends Controller
{
    public function __construct(protected NotificationService $notifications)
    {
    }

    /** Statistik dashboard operator, seluruhnya dihitung dari database (KF05). */
    public function index(Request $request): JsonResponse
    {
        $machine = Machine::orderBy('machine_id')->first();
        $slots = MachineSlot::query()->when($machine, fn ($q) => $q->where('machine_id', $machine->machine_id));

        $topSeller = RevenueReport::topProducts(1)->first();
        $online = $machine?->isOnline() ?? false;

        return ApiResponse::success([
            'machine' => $machine ? [
                'id' => $machine->machine_code,
                'name' => $machine->machine_name,
                'status' => $online ? 'ONLINE' : 'OFFLINE',
                'is_online' => $online,
                'is_simulated' => $machine->isSimulatedOnline(),
                'location' => $machine->location,
                'last_seen_at' => $machine->last_seen_at?->toIso8601String(),
                'target_temperature' => (int) round((float) (clone $slots)->avg('temperature')),
                'temperature_c' => $machine->temperature_c,
                'network_ms' => $machine->network_ms,
            ] : null,
            'summary' => [
                'revenue_today' => RevenueReport::summary()['today'],
                'total_transactions' => Transaction::whereDate('created_at', today())->count(),
                'paid_transactions' => Transaction::whereDate('paid_at', today())->whereIn('status', RevenueReport::PAID_STATUSES)->count(),
                'stock_remaining' => (int) (clone $slots)->sum('stock_qty'),
                'stock_total' => (int) (clone $slots)->sum('max_capacity'),
                'top_seller' => $topSeller?->product_name,
            ],
            'unread_notifications_count' => $this->notifications->unreadCountFor($request->user()),
            'sold_today' => $this->soldToday($machine?->machine_id),
            'trends' => RevenueReport::trends(),
        ]);
    }

    /** Per slot: porsi & pendapatan hari ini + sisa stok (semua slot aktif, terlaris di atas). */
    private function soldToday(?int $machineId): array
    {
        $sales = DB::table('transaction_items')
            ->join('transactions', 'transaction_items.transaction_id', '=', 'transactions.transaction_id')
            ->whereIn('transactions.status', RevenueReport::PAID_STATUSES)
            ->whereBetween('transactions.paid_at', [now()->startOfDay(), now()->endOfDay()])
            ->select('transaction_items.slot_id', DB::raw('SUM(transaction_items.quantity) as qty'), DB::raw('SUM(transaction_items.subtotal) as revenue'))
            ->groupBy('transaction_items.slot_id')
            ->get()
            ->keyBy('slot_id');

        return MachineSlot::with('product')
            ->when($machineId, fn ($q) => $q->where('machine_id', $machineId))
            ->where('is_active', true)
            ->whereNotNull('product_id')
            ->get()
            ->map(fn (MachineSlot $slot) => [
                'product_name' => $slot->product?->product_name,
                'slot_code' => $slot->slot_code,
                'image_url' => PublicUrl::make($slot->product?->image_url),
                'sold' => (int) ($sales[$slot->slot_id]->qty ?? 0),
                'revenue' => (int) round((float) ($sales[$slot->slot_id]->revenue ?? 0)),
                'stock_qty' => (int) $slot->stock_qty,
                'capacity' => (int) $slot->max_capacity,
                'is_low' => (int) $slot->stock_qty <= (int) $slot->low_stock_threshold,
            ])
            ->sortByDesc('sold')
            ->values()
            ->all();
    }
}
