<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\Machine;
use App\Models\Transaction;
use App\Services\Reports\FinancialExportService;
use App\Services\Reports\RevenueReport;
use App\Support\ApiResponse;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** Laporan pendapatan & ekspor laporan keuangan (KF06). Dilindungi auth:sanctum + role:operator. */
class RevenueController extends Controller
{
    public function index(): JsonResponse
    {
        $recent = Transaction::with(['items.product', 'machine', 'payment'])
            ->whereIn('status', RevenueReport::PAID_STATUSES)
            ->latest('paid_at')
            ->limit(20)
            ->get()
            ->map(fn (Transaction $t) => [
                'order_code' => $t->order_code,
                'total_amount' => (int) round((float) $t->total_amount),
                'paid_at' => $t->paid_at?->toIso8601String(),
                'status' => $t->status,
                'payment_status' => $t->payment?->status ?? 'paid',
                'payment_method' => $t->payment?->payment_method ?? 'QRIS',
                'machine_code' => $t->machine?->machine_code,
                'items' => $t->items->map(fn ($i) => ($i->product?->product_name ?? 'Menu') . ' x' . $i->quantity)->values(),
            ]);

        $machine = Machine::query()->orderBy('machine_id')->first();
        $now = CarbonImmutable::now();
        $months = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

        return ApiResponse::success([
            'summary' => RevenueReport::summary(),
            'trends' => RevenueReport::trends(),
            'machine' => $machine ? [
                'code' => $machine->machine_code,
                'name' => $machine->machine_name,
            ] : null,
            // Makanan terlaris BULAN INI (sesuai desain), beserta total pendapatan bulan ini untuk persentase.
            'top_products_period' => [
                'label' => $months[$now->month - 1],
                'year' => $now->year,
                'total_revenue' => RevenueReport::monthRevenue($now),
            ],
            'top_products' => RevenueReport::topProducts(5, $now->startOfMonth(), $now->endOfMonth())->map(function ($p) {
                $p->image_url = PublicUrl::make($p->image_url);
                $p->price = (int) round($p->price);
                $p->total_sold = (int) $p->total_sold;
                $p->total_revenue = (int) round($p->total_revenue);
                return $p;
            })->values(),
            'recent_transactions' => $recent,
        ]);
    }

    /** Ekspor laporan keuangan ke Excel (.xlsx) atau CSV (.csv). */
    public function export(Request $request, FinancialExportService $exporter): Response
    {
        $data = $request->validate([
            'period' => 'nullable|string|in:today,week,month,year,all,custom,hari_ini,minggu_ini,bulan_ini,tahun_ini',
            'format' => 'nullable|string|in:xlsx,csv',
            'from' => 'nullable|date_format:Y-m-d',
            'to' => 'nullable|date_format:Y-m-d',
            'paid_only' => 'nullable|boolean',
        ]);

        $period = $data['period'] ?? 'today';
        $format = $data['format'] ?? 'xlsx';
        $paidOnly = array_key_exists('paid_only', $data) ? (bool) $data['paid_only'] : true;

        $dataset = $exporter->buildDataset(
            $period,
            $data['from'] ?? null,
            $data['to'] ?? null,
            $paidOnly
        );

        if ($format === 'csv') {
            $content = $exporter->toCsv($dataset);

            return response($content, 200, [
                'Content-Type' => 'text/csv; charset=UTF-8',
                'Content-Disposition' => 'attachment; filename="' . $dataset['filename_base'] . '.csv"',
                'Cache-Control' => 'no-store, no-cache',
            ]);
        }

        $content = $exporter->toXlsx($dataset);

        return response($content, 200, [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'Content-Disposition' => 'attachment; filename="' . $dataset['filename_base'] . '.xlsx"',
            'Cache-Control' => 'no-store, no-cache',
        ]);
    }
}
