<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Models\AuditLog;
use App\Models\PaymentCallback;
use App\Models\Transaction;
use App\Services\Payment\PaymentSettlementService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Pembayaran bermasalah yang perlu tindakan operator (KF04 / KF06):
 *  - needs_refund    : uang masuk tetapi pesanan sudah dibatalkan / kedaluwarsa tanpa stok
 *  - amount_mismatch : notifikasi gateway bertanda tangan sah tetapi nominalnya tidak sama dengan tagihan
 * Notifikasi dengan tanda tangan palsu tidak ditampilkan (itu serangan, bukan pembayaran).
 */
class PaymentIssueController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $data = $request->validate(['per_page' => 'nullable|integer|min:1|max:100']);
        $limit = (int) ($data['per_page'] ?? 50);

        $refunds = AuditLog::where('action', PaymentSettlementService::ISSUE_ACTION)
            ->where('entity_type', 'transaction')
            ->latest('created_at')
            ->limit($limit)
            ->get();

        $transactions = Transaction::with(['payment', 'user'])
            ->whereIn('transaction_id', $refunds->pluck('entity_id'))
            ->get()
            ->keyBy('transaction_id');

        $items = $refunds->map(function (AuditLog $log) use ($transactions) {
            $trx = $transactions->get($log->entity_id);

            return [
                'type' => 'needs_refund',
                'order_code' => $trx?->order_code,
                'amount' => $trx ? (int) round((float) $trx->total_amount) : null,
                'order_status' => $trx?->status,
                'payment_reference' => $trx?->payment?->gateway_reference,
                'customer' => $trx?->user?->full_name ?? 'Tamu',
                'message' => $log->description,
                'occurred_at' => $log->created_at?->toIso8601String(),
            ];
        });

        $mismatches = PaymentCallback::where('signature_valid', true)
            ->where('verification_status', 'rejected')
            ->latest('received_at')
            ->limit($limit)
            ->get()
            ->map(fn (PaymentCallback $c) => [
                'type' => 'amount_mismatch',
                'order_code' => $c->payload['order_id'] ?? null,
                'amount' => isset($c->payload['gross_amount']) ? (int) round((float) $c->payload['gross_amount']) : null,
                'order_status' => null,
                'payment_reference' => $c->gateway_reference,
                'customer' => null,
                'message' => $c->note,
                'occurred_at' => $c->received_at?->toIso8601String(),
            ]);

        $all = $items->concat($mismatches)->sortByDesc('occurred_at')->values();

        return ApiResponse::success([
            'count' => $all->count(),
            'issues' => $all,
        ], $all->isEmpty() ? 'Tidak ada pembayaran bermasalah.' : 'Pembayaran yang perlu ditinjau.');
    }
}
