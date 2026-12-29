<?php

namespace App\Http\Controllers\Api\Operator;

use App\Exceptions\ApiException;
use App\Http\Controllers\Controller;
use App\Models\AuditLog;
use App\Models\Transaction;
use App\Services\Hardware\HardwareTriggerService;
use App\Services\Hardware\ProcessProgressService;
use App\Services\Reports\FinancialExportService;
use App\Services\Reports\RevenueReport;
use App\Support\ApiResponse;
use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** Pemantauan pesanan & transaksi (KF06) serta kendali manual proses mesin oleh operator. */
class OrderController extends Controller
{
    private const RELATIONS = ['items.product', 'items.slot', 'machine', 'payment', 'process', 'user'];

    private const STATUSES = ['pending', 'paid', 'processing', 'completed', 'failed', 'cancelled', 'expired'];
    private const PAYMENT_STATUSES = ['pending', 'paid', 'cancelled', 'expired', 'failed'];

    public function __construct(
        protected HardwareTriggerService $hardware,
        protected ProcessProgressService $progress,
    ) {
    }

    /** Daftar pesanan terbaru. Filter: status, payment_status, q, date, from, to, per_page. */
    public function index(Request $request): JsonResponse
    {
        $data = $this->validateFilters($request, true);
        $baseQuery = $this->filteredQuery($data);

        $summaryQuery = clone $baseQuery;
        $page = (clone $baseQuery)->with(self::RELATIONS)
            ->latest('created_at')
            ->paginate((int) ($data['per_page'] ?? 20));

        // Majukan status proses (bila mesin tidak terhubung), lalu muat ulang SEKALI untuk seluruh halaman.
        $page->getCollection()->each(fn (Transaction $t) => $t->process ? $this->progress->advance($t->process) : null);
        $fresh = Transaction::with(self::RELATIONS)
            ->whereIn('transaction_id', $page->getCollection()->pluck('transaction_id'))
            ->get()
            ->keyBy('transaction_id');

        return ApiResponse::success([
            'summary' => [
                'total_orders' => (clone $summaryQuery)->count(),
                'paid_orders' => (clone $summaryQuery)->whereIn('status', RevenueReport::PAID_STATUSES)->count(),
                'pending_orders' => (clone $summaryQuery)->where('status', 'pending')->count(),
                'failed_orders' => (clone $summaryQuery)->whereIn('status', ['failed', 'cancelled', 'expired'])->count(),
                'total_revenue' => (int) round((float) (clone $summaryQuery)->whereIn('status', RevenueReport::PAID_STATUSES)->sum('total_amount')),
            ],
            'orders' => $page->getCollection()
                ->map(fn (Transaction $t) => $this->row($fresh->get($t->transaction_id) ?? $t))
                ->values(),
            'meta' => [
                'page' => $page->currentPage(),
                'per_page' => $page->perPage(),
                'total' => $page->total(),
                'last_page' => $page->lastPage(),
            ],
        ]);
    }

    /** Ekspor daftar transaksi (termasuk pending/dibatalkan/kedaluwarsa) mengikuti filter aktif. */
    public function export(Request $request, FinancialExportService $exporter): Response
    {
        $data = $this->validateFilters($request, false);
        $format = $data['format'] ?? 'xlsx';

        $transactions = $this->filteredQuery($data)
            ->with(self::RELATIONS)
            ->latest('created_at')
            ->get();

        $start = ! empty($data['date'])
            ? CarbonImmutable::parse($data['date'])->startOfDay()
            : (! empty($data['from']) ? CarbonImmutable::parse($data['from'])->startOfDay() : null);
        $end = ! empty($data['date'])
            ? CarbonImmutable::parse($data['date'])->endOfDay()
            : (! empty($data['to']) ? CarbonImmutable::parse($data['to'])->endOfDay() : null);

        $dataset = $exporter->packDataset($transactions, [
            'period' => 'custom',
            'period_name' => 'Daftar Transaksi',
            'start' => $start,
            'end' => $end,
            'paid_only' => false,
            'filename_prefix' => 'daftar-transaksi-hotpay',
        ]);

        if ($format === 'csv') {
            return response($exporter->toCsv($dataset), 200, [
                'Content-Type' => 'text/csv; charset=UTF-8',
                'Content-Disposition' => 'attachment; filename="' . $dataset['filename_base'] . '.csv"',
                'Cache-Control' => 'no-store, no-cache',
            ]);
        }

        return response($exporter->toXlsx($dataset), 200, [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'Content-Disposition' => 'attachment; filename="' . $dataset['filename_base'] . '.xlsx"',
            'Cache-Control' => 'no-store, no-cache',
        ]);
    }

    /** @return array<string, mixed> */
    protected function validateFilters(Request $request, bool $forList): array
    {
        $rules = [
            'status' => 'nullable|string|in:' . implode(',', self::STATUSES),
            'payment_status' => 'nullable|string|in:' . implode(',', self::PAYMENT_STATUSES),
            'q' => 'nullable|string|max:40',
            'date' => 'nullable|date_format:Y-m-d',
            'from' => 'nullable|date_format:Y-m-d',
            'to' => 'nullable|date_format:Y-m-d',
        ];
        if ($forList) {
            $rules['per_page'] = 'nullable|integer|min:1|max:100';
        } else {
            $rules['format'] = 'nullable|string|in:xlsx,csv';
        }

        return $request->validate($rules);
    }

    /** @param array<string, mixed> $data */
    protected function filteredQuery(array $data): Builder
    {
        return Transaction::query()
            ->when($data['status'] ?? null, fn ($q, $s) => $q->where('status', $s))
            ->when($data['payment_status'] ?? null, fn ($q, $ps) => $q->whereHas('payment', fn ($p) => $p->where('status', $ps)))
            ->when($data['q'] ?? null, function ($q, $s) {
                $like = '%' . addcslashes($s, '%_\\') . '%';
                $q->where(function ($w) use ($like) {
                    $w->where('order_code', 'like', $like)
                        ->orWhereHas('user', fn ($u) => $u->where('full_name', 'like', $like)->orWhere('phone', 'like', $like))
                        ->orWhereHas('items.product', fn ($p) => $p->where('product_name', 'like', $like));
                });
            })
            ->when($data['date'] ?? null, fn ($q, $d) => $q->whereDate('created_at', $d))
            ->when($data['from'] ?? null, fn ($q, $f) => $q->whereDate('created_at', '>=', $f))
            ->when($data['to'] ?? null, fn ($q, $t) => $q->whereDate('created_at', '<=', $t));
    }

    public function show(string $orderCode): JsonResponse
    {
        $trx = Transaction::with(self::RELATIONS)->where('order_code', $orderCode)->first();
        if (! $trx) {
            return ApiResponse::error('Pesanan tidak ditemukan.', 404);
        }
        if ($trx->process) {
            $this->progress->advance($trx->process);
            $trx = $trx->fresh(self::RELATIONS);
        }

        return ApiResponse::success($this->row($trx));
    }

    /**
     * Kendali manual proses mesin.
     *  retry    : kirim ulang perintah pemanasan (pesanan sudah dibayar, proses gagal / macet)
     *  ready    : tandai makanan siap diambil
     *  complete : tandai pesanan selesai
     *  fail     : tandai proses gagal (wajib alasan)
     */
    public function control(Request $request, string $orderCode): JsonResponse
    {
        $data = $request->validate([
            'action' => 'required|string|in:retry,ready,complete,fail',
            'reason' => 'required_if:action,fail|nullable|string|max:200',
        ]);

        $trx = Transaction::with(self::RELATIONS)->where('order_code', $orderCode)->first();
        if (! $trx) {
            return ApiResponse::error('Pesanan tidak ditemukan.', 404);
        }

        $process = $trx->process;
        $action = $data['action'];

        if ($action === 'retry') {
            if (! $trx->paid_at || ! in_array($trx->status, ['paid', 'processing', 'failed'], true)) {
                throw new ApiException('Hanya pesanan yang sudah dibayar dan belum selesai yang dapat diulang.', 422);
            }
            $this->hardware->triggerHeatingAndDispense($trx);
        } else {
            if (! $process) {
                throw new ApiException('Pesanan ini belum memiliki proses mesin.', 422);
            }
            if (in_array($process->status, ['completed', 'failed'], true)) {
                throw new ApiException("Proses sudah berakhir ({$process->status}). Gunakan \"retry\" bila perlu mengulang.", 422);
            }
            $status = match ($action) {
                'ready' => 'ready_for_pickup',
                'complete' => 'completed',
                'fail' => 'failed',
            };
            $this->hardware->updateProcessStatus($process->process_id, $status, $data['reason'] ?? null);
        }

        AuditLog::record(
            action: 'OPERATOR_PROCESS_' . strtoupper($action),
            entityType: 'transaction',
            entityId: $trx->transaction_id,
            description: "Operator {$request->user()->full_name}: {$action} untuk order {$trx->order_code}"
                . (! empty($data['reason']) ? " ({$data['reason']})" : ''),
            actorType: 'operator',
            userId: $request->user()->user_id
        );

        return ApiResponse::success($this->row($trx->fresh(self::RELATIONS)), 'Perintah dijalankan.');
    }

    /** @return array<string, mixed> */
    protected function row(Transaction $t): array
    {
        return [
            'order_code' => $t->order_code,
            'status' => $t->status,
            'payment_status' => $t->payment?->status ?? 'pending',
            'payment_method' => $t->payment?->payment_method ?? 'QRIS',
            'payment_reference' => $t->payment?->gateway_reference,
            'is_guest' => $t->user_id === null,
            'total_amount' => (int) round((float) $t->total_amount),
            'created_at' => $t->created_at?->toIso8601String(),
            'paid_at' => $t->paid_at?->toIso8601String(),
            'customer' => [
                'name' => $t->user?->full_name ?? 'Tamu',
                'phone' => $t->user?->phone,
            ],
            'machine_code' => $t->machine?->machine_code,
            'items' => $t->items->map(fn ($i) => [
                'product' => $i->product?->product_name,
                'slot' => $i->slot?->slot_code,
                'quantity' => (int) $i->quantity,
                'subtotal' => (int) round((float) $i->subtotal),
            ])->values(),
            'process' => $t->process ? [
                'process_id' => $t->process->process_id,
                'status' => $t->process->status,
                'heating_started_at' => $t->process->heating_started_at?->toIso8601String(),
                'dispensed_at' => $t->process->dispensed_at?->toIso8601String(),
                'completed_at' => $t->process->completed_at?->toIso8601String(),
                'error_message' => $t->process->error_message,
            ] : null,
        ];
    }
}
