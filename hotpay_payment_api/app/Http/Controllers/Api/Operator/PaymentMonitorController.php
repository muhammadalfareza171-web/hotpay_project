<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Models\AuditLog;
use App\Models\Payment;
use App\Models\PaymentCallback;
use App\Models\Transaction;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Pemantauan pembayaran untuk operator (perlu auth:sanctum + role:operator).
 */
class PaymentMonitorController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $filters = $request->validate([
            'status' => 'nullable|string|in:pending,paid,cancelled,expired,failed',
            'environment' => 'nullable|string|in:mock,sandbox,production',
            'method' => 'nullable|string|max:30',
            'q' => 'nullable|string|max:60',
            'from' => 'nullable|date',
            'to' => 'nullable|date',
            'per_page' => 'nullable|integer|min:1|max:100',
        ]);

        $query = Payment::with(['transaction.user', 'transaction.machine'])
            ->latest('created_at')
            ->latest('payment_id');

        if (! empty($filters['status'])) {
            $query->where('status', $filters['status']);
        }
        if (! empty($filters['environment'])) {
            $query->where('environment', $filters['environment']);
        }
        if (! empty($filters['method'])) {
            $query->where('payment_method', $filters['method']);
        }
        if (! empty($filters['from'])) {
            $query->whereDate('created_at', '>=', $filters['from']);
        }
        if (! empty($filters['to'])) {
            $query->whereDate('created_at', '<=', $filters['to']);
        }
        if (! empty($filters['q'])) {
            $like = '%' . addcslashes(trim($filters['q']), '%_\\') . '%';
            $query->where(function ($sub) use ($like) {
                $sub->where('gateway_reference', 'LIKE', $like)
                    ->orWhereHas('transaction', fn ($t) => $t->where('order_code', 'LIKE', $like));
            });
        }

        $summary = [
            'total_count' => (clone $query)->count(),
            'paid_count' => (clone $query)->where('status', 'paid')->count(),
            'pending_count' => (clone $query)->where('status', 'pending')->count(),
            'paid_amount' => (int) round((float) (clone $query)->where('status', 'paid')->sum('amount')),
        ];

        $perPage = (int) ($filters['per_page'] ?? 20);
        $paginator = $query->paginate($perPage);

        $items = collect($paginator->items())->map(fn (Payment $p) => [
            'payment_id' => $p->payment_id,
            'order_code' => $p->transaction?->order_code,
            'gateway_name' => $p->gateway_name,
            'gateway_reference' => $p->gateway_reference,
            'payment_method' => $p->payment_method,
            'environment' => $p->environment,
            'amount' => (int) round((float) $p->amount),
            'status' => $p->status,
            'transaction_status' => $p->transaction?->status,
            'customer_name' => $p->transaction?->user?->full_name ?? 'Tamu',
            'machine_code' => $p->transaction?->machine?->machine_code,
            'expires_at' => $p->expires_at?->toIso8601String(),
            'paid_at' => $p->paid_at?->toIso8601String(),
            'created_at' => $p->created_at?->toIso8601String(),
        ])->values();

        return ApiResponse::success([
            'summary' => $summary,
            'items' => $items,
            'pagination' => [
                'current_page' => $paginator->currentPage(),
                'last_page' => $paginator->lastPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
            ],
        ], 'Daftar pembayaran.');
    }

    public function show(string $orderCode): JsonResponse
    {
        $trx = Transaction::with(['payment.callbacks', 'items.product', 'user', 'machine'])
            ->where('order_code', $orderCode)
            ->first();

        if (! $trx || ! $trx->payment) {
            return ApiResponse::error('Pembayaran tidak ditemukan.', 404);
        }

        $payment = $trx->payment;
        $auditLogs = AuditLog::where(function ($q) use ($payment, $trx) {
            $q->where(fn ($sub) => $sub->where('entity_type', 'payment')->where('entity_id', $payment->payment_id))
                ->orWhere(fn ($sub) => $sub->where('entity_type', 'transaction')->where('entity_id', $trx->transaction_id));
        })
            ->latest('created_at')
            ->get()
            ->map(fn (AuditLog $log) => [
                'action' => $log->action,
                'actor_type' => $log->actor_type,
                'description' => $log->description,
                'ip_address' => $log->ip_address,
                'created_at' => $log->created_at?->toIso8601String(),
            ]);

        return ApiResponse::success([
            'payment_id' => $payment->payment_id,
            'order_code' => $trx->order_code,
            'gateway_name' => $payment->gateway_name,
            'gateway_reference' => $payment->gateway_reference,
            'payment_method' => $payment->payment_method,
            'environment' => $payment->environment,
            'amount' => (int) round((float) $payment->amount),
            'status' => $payment->status,
            'transaction_status' => $trx->status,
            'customer' => $trx->user ? [
                'user_id' => $trx->user->user_id,
                'full_name' => $trx->user->full_name,
                'email' => $trx->user->email,
                'phone' => $trx->user->phone,
            ] : null,
            'machine' => $trx->machine ? [
                'machine_code' => $trx->machine->machine_code,
                'machine_name' => $trx->machine->machine_name,
                'location' => $trx->machine->location,
            ] : null,
            'items' => $trx->items->map(fn ($item) => [
                'product_id' => $item->product_id,
                'product_name' => $item->product?->product_name,
                'quantity' => (int) $item->quantity,
                'unit_price' => (int) round((float) $item->unit_price),
                'subtotal' => (int) round((float) $item->subtotal),
            ])->values(),
            'callbacks' => $payment->callbacks->sortByDesc('received_at')->values()->map(fn (PaymentCallback $c) => [
                'callback_id' => $c->callback_id,
                'gateway_reference' => $c->gateway_reference,
                'gateway_status' => $c->gateway_status,
                'signature_valid' => $c->signature_valid,
                'verification_status' => $c->verification_status,
                'note' => $c->note,
                'payload' => $c->payload,
                'received_at' => $c->received_at?->toIso8601String(),
                'processed_at' => $c->processed_at?->toIso8601String(),
            ]),
            'audit_logs' => $auditLogs,
            'expires_at' => $payment->expires_at?->toIso8601String(),
            'paid_at' => $payment->paid_at?->toIso8601String(),
            'created_at' => $payment->created_at?->toIso8601String(),
        ], 'Detail pembayaran operator.');
    }

    public function callbacks(string $orderCode): JsonResponse
    {
        $trx = Transaction::with('payment.callbacks')->where('order_code', $orderCode)->first();
        if (! $trx || ! $trx->payment) {
            return ApiResponse::error('Pembayaran tidak ditemukan.', 404);
        }

        $callbacks = $trx->payment->callbacks
            ->sortByDesc('received_at')
            ->values()
            ->map(fn (PaymentCallback $c) => [
                'callback_id' => $c->callback_id,
                'gateway_reference' => $c->gateway_reference,
                'gateway_status' => $c->gateway_status,
                'signature_valid' => $c->signature_valid,
                'verification_status' => $c->verification_status,
                'note' => $c->note,
                'payload' => $c->payload,
                'received_at' => $c->received_at?->toIso8601String(),
                'processed_at' => $c->processed_at?->toIso8601String(),
            ]);

        return ApiResponse::success([
            'order_code' => $trx->order_code,
            'count' => $callbacks->count(),
            'callbacks' => $callbacks,
        ], 'Riwayat callback Midtrans.');
    }
}
