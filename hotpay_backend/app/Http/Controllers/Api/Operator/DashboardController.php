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

        $soldToday = $this->soldToday($machine?->machine_id);
        $topToday = collect($soldToday)->first(fn ($r) => $r['sold'] > 0); // sudah terurut terlaris
        $online = $machine?->isOnline() ?? false;

        $avgSlotTemp = (int) round((float) (clone $slots)->avg('temperature'));
        $tempC = $machine?->temperature_c ?? ($avgSlotTemp ?: null);
        $networkMs = $machine?->network_ms;

        return ApiResponse::success([
            'machine' => $machine ? [
                'id' => $machine->machine_code,
                'name' => $machine->machine_name,
                'status' => $online ? 'ONLINE' : 'OFFLINE',
                'is_online' => $online,
                // is_live: mesin asli/simulator benar-benar mengirim sinyal dalam jendela waktu.
                // is_simulated: online HANYA karena mode simulasi (tidak ada sinyal) -> aplikasi menampilkan "Mode simulasi".
                'is_live' => $machine->isLive(),
                'is_simulated' => ! $machine->isLive() && $machine->isSimulatedOnline(),
                'location' => $machine->location,
                'last_seen_at' => $machine->last_seen_at?->toIso8601String(),
                'target_temperature' => (int) round((float) (clone $slots)->avg('temperature')),
                'temperature_c' => $tempC,
                'temperature_status' => $this->temperatureStatus($tempC),
                'network_ms' => $networkMs,
                'network_status' => $this->networkStatus($online, $networkMs),
                'seconds_since_seen' => $machine->last_seen_at ? (int) $machine->last_seen_at->diffInSeconds(now(), true) : null,
            ] : null,
            'summary' => [
                'revenue_today' => RevenueReport::summary()['today'],
                'total_transactions' => Transaction::whereDate('created_at', today())->count(),
                'paid_transactions' => Transaction::whereDate('paid_at', today())->whereIn('status', RevenueReport::PAID_STATUSES)->count(),
                'stock_remaining' => (int) (clone $slots)->sum('stock_qty'),
                'stock_total' => (int) (clone $slots)->sum('max_capacity'),
                'top_seller' => $topToday['product_name'] ?? null,
                'top_seller_sold' => (int) ($topToday['sold'] ?? 0),
                'low_stock_count' => (int) (clone $slots)->where('is_active', true)->whereNotNull('product_id')->whereColumn('stock_qty', '<=', 'low_stock_threshold')->count(),
            ],
            'unread_notifications_count' => $this->notifications->unreadCountFor($request->user()),
            'sold_today' => $soldToday,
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
                'temperature' => $slot->temperature !== null ? (int) $slot->temperature : null,
                'low_stock_threshold' => (int) $slot->low_stock_threshold,
                'slot_id' => $slot->slot_id,
                'product_id' => $slot->product_id,
                'is_low' => (int) $slot->stock_qty <= (int) $slot->low_stock_threshold,
                'is_out_of_stock' => (int) $slot->stock_qty === 0,
            ])
            ->sortByDesc('sold')
            ->values()
            ->all();
    }

    private function temperatureStatus(?int $c): string
    {
        if ($c === null) {
            return '-';
        }

        return match (true) {
            $c >= (int) config('operator.temperature_hot_min_c', 60) => 'Panas',
            $c <= (int) config('operator.temperature_cold_max_c', 30) => 'Dingin',
            default => 'Hangat',
        };
    }

    private function networkStatus(bool $online, ?int $ms): string
    {
        if (! $online) {
            return 'Terputus';
        }

        if ($ms === null) {
            return 'Terhubung';
        }

        return $ms >= (int) config('operator.network_slow_ms', 300) ? 'Lambat' : 'Stabil';
    }
}
