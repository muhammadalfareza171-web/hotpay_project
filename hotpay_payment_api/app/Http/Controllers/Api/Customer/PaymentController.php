<?php

namespace App\Http\Controllers\Api\Customer;

use App\Http\Controllers\Controller;
use App\Models\Transaction;
use App\Services\Payment\MidtransService;
use App\Services\Payment\PaymentSettlementService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;

/**
 * Endpoint khusus informasi & aksi pembayaran (pelanggan login atau tamu dengan X-Guest-Token).
 */
class PaymentController extends Controller
{
    public function __construct(
        protected MidtransService $midtrans,
        protected PaymentSettlementService $settlement,
    ) {
    }

    /**
     * Ambil detail pembayaran untuk order tertentu milik pelanggan login atau tamu.
     */
    public function show(Request $request, string $orderCode): JsonResponse
    {
        $trx = $this->findOwned($request, $orderCode, ['payment', 'machine']);
        if (! $trx || ! $trx->payment) {
            return ApiResponse::error('Pembayaran tidak ditemukan.', 404);
        }

        return ApiResponse::success($this->formatPayment($trx), 'Detail pembayaran.');
    }

    /**
     * Sinkronisasi status pembayaran langsung ke Midtrans API (dibatasi cache lock 4 detik per order).
     */
    public function sync(Request $request, string $orderCode): JsonResponse
    {
        $trx = $this->findOwned($request, $orderCode, ['payment', 'machine']);
        if (! $trx || ! $trx->payment) {
            return ApiResponse::error('Pembayaran tidak ditemukan.', 404);
        }

        $syncedWithGateway = false;
        $payment = $trx->payment;

        if ($trx->status === 'pending') {
            $isMock = $payment->environment === 'mock'
                || PaymentSettlementService::isMockReference($payment->gateway_reference);

            if (! $isMock && $this->midtrans->hasValidCredentials() && Cache::add("midtrans-sync:{$trx->order_code}", 1, 4)) {
                $status = $this->midtrans->checkStatus($trx->order_code);
                $txStatus = $status['transaction_status'] ?? null;
                $fraud = $status['fraud_status'] ?? null;
                $syncedWithGateway = true;

                if (in_array($txStatus, ['settlement', 'capture'], true) && $fraud !== 'challenge') {
                    $paid = (int) round((float) ($status['gross_amount'] ?? 0));
                    if ($paid === (int) round((float) $trx->total_amount)) {
                        $this->settlement->settle($trx, (string) ($status['transaction_id'] ?? $payment->gateway_reference));
                    }
                } elseif (in_array($txStatus, ['deny', 'cancel'], true)) {
                    $this->settlement->cancel($trx, 'cancelled', 'Dibatalkan di gateway');
                } elseif ($txStatus === 'expire') {
                    $this->settlement->cancel($trx, 'expired', 'Kedaluwarsa di gateway');
                }
            }

            $trx->refresh()->load(['payment', 'machine']);
            $this->settlement->expireIfOverdue($trx);
            $trx->refresh()->load(['payment', 'machine']);
        }

        $data = $this->formatPayment($trx);
        $data['synced_with_gateway'] = $syncedWithGateway;

        return ApiResponse::success($data, 'Status pembayaran berhasil diperbarui.');
    }

    /**
     * Buat Midtrans Snap Token & redirect URL untuk pesanan pending yang sudah ada.
     */
    public function createSnap(Request $request): JsonResponse
    {
        $data = $request->validate([
            'order_code' => 'required|string|max:40',
        ]);

        $trx = $this->findOwned($request, $data['order_code'], ['payment', 'items.product', 'user']);
        if (! $trx || ! $trx->payment) {
            return ApiResponse::error('Transaksi tidak ditemukan.', 404);
        }

        if ($trx->status !== 'pending') {
            return ApiResponse::error("Transaksi tidak dapat dibayar karena berstatus {$trx->status}.", 409);
        }

        $this->settlement->expireIfOverdue($trx);
        $trx->refresh();
        if ($trx->status !== 'pending') {
            return ApiResponse::error('Transaksi telah kedaluwarsa.', 409);
        }

        $items = $trx->items->map(fn ($item) => [
            'id' => (string) $item->product_id,
            'price' => (int) round((float) $item->unit_price),
            'quantity' => (int) $item->quantity,
            'name' => mb_strimwidth($item->product?->product_name ?? 'Menu HotPay', 0, 45, '...'),
        ])->values()->all();

        $customer = $trx->user ? array_filter([
            'first_name' => $trx->user->full_name,
            'email' => $trx->user->email,
            'phone' => $trx->user->phone,
        ]) : [
            'first_name' => 'Tamu HotPay',
        ];

        // Order ID terpisah untuk Snap agar tidak bentrok dengan charge QRIS sebelumnya.
        $snapResult = $this->midtrans->createSnapTransaction(
            $trx->order_code,
            (int) round((float) $trx->total_amount),
            $items,
            $customer
        );

        if (! ($snapResult['success'] ?? false)) {
            $reason = config('app.debug') && ! empty($snapResult['message']) ? ' (' . $snapResult['message'] . ')' : '';

            return ApiResponse::error('Token pembayaran Snap belum dapat dibuat.' . $reason, 502);
        }

        return ApiResponse::success([
            'order_code' => $trx->order_code,
            'amount' => (int) round((float) $trx->total_amount),
            'snap_token' => $snapResult['token'] ?? null,
            'redirect_url' => $snapResult['redirect_url'] ?? null,
            'environment' => ($snapResult['is_mock'] ?? false) ? 'mock' : $this->midtrans->environment(),
            'is_simulated' => (bool) ($snapResult['is_mock'] ?? false),
        ], 'Token pembayaran Snap berhasil dibuat.');
    }

    /**
     * Cari transaksi milik customer yang login atau tamu dengan X-Guest-Token yang cocok.
     */
    protected function findOwned(Request $request, string $orderCode, array $with = []): ?Transaction
    {
        $user = $request->user();
        if ($user) {
            return Transaction::with($with)
                ->where('order_code', $orderCode)
                ->where('user_id', $user->user_id)
                ->first();
        }

        $guestToken = trim((string) ($request->header('X-Guest-Token') ?: $request->query('guest_token') ?: $request->input('guest_token', '')));
        if ($guestToken === '') {
            return null;
        }

        $trx = Transaction::with($with)
            ->where('order_code', $orderCode)
            ->whereNull('user_id')
            ->whereNotNull('guest_token')
            ->first();

        return ($trx && hash_equals((string) $trx->guest_token, $guestToken)) ? $trx : null;
    }

    /** @return array<string, mixed> */
    protected function formatPayment(Transaction $trx): array
    {
        $payment = $trx->payment;
        $environment = $payment?->environment ?? 'sandbox';

        return [
            'payment_id' => $payment?->payment_id,
            'order_code' => $trx->order_code,
            'gateway_name' => $payment?->gateway_name ?? 'Midtrans',
            'gateway_reference' => $payment?->gateway_reference,
            'payment_method' => $payment?->payment_method ?? 'QRIS',
            'environment' => $environment,
            'is_simulated' => $environment === 'mock',
            'amount' => (int) round((float) ($payment?->amount ?? $trx->total_amount)),
            'payment_status' => $payment?->status ?? 'pending',
            'transaction_status' => $trx->status,
            'qris_payload' => $payment?->qris_payload,
            'machine_code' => $trx->machine?->machine_code,
            'expires_at' => ($payment?->expires_at ?? $trx->expired_at)?->toIso8601String(),
            'paid_at' => ($payment?->paid_at ?? $trx->paid_at)?->toIso8601String(),
            'created_at' => $payment?->created_at?->toIso8601String(),
        ];
    }
}
