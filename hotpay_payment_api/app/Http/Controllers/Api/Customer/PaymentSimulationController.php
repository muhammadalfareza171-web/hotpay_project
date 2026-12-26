<?php

namespace App\Http\Controllers\Api\Customer;

use App\Http\Controllers\Controller;
use App\Models\Transaction;
use App\Services\Payment\PaymentSettlementService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PaymentSimulationController extends Controller
{
    public function __construct(protected PaymentSettlementService $settlement)
    {
    }

    /**
     * Pelunasan lokal HANYA untuk QR mock (tanpa kunci Midtrans).
     * QR sandbox / production sudah nyata di Midtrans, jadi hanya Midtrans (webhook / checkStatus)
     * yang boleh melunasinya. Dengan begitu status di aplikasi dan di dashboard Midtrans selalu sama.
     */
    public function simulatePaymentSuccess(Request $request, string $orderCode): JsonResponse
    {
        if (app()->isProduction()) {
            return ApiResponse::error('Tidak tersedia.', 404);
        }

        $transaction = Transaction::with('payment')->where('order_code', $orderCode)->first();
        if (! $transaction) {
            return ApiResponse::error('Transaksi tidak ditemukan.', 404);
        }

        $user = $request->user();
        if ($user) {
            if ((int) $transaction->user_id !== (int) $user->user_id) {
                return ApiResponse::error('Transaksi tidak ditemukan.', 404);
            }
        } else {
            $guestToken = trim((string) ($request->header('X-Guest-Token') ?: $request->query('guest_token') ?: $request->input('guest_token', '')));
            if ($transaction->user_id !== null || $guestToken === '' || ! $transaction->guest_token || ! hash_equals((string) $transaction->guest_token, $guestToken)) {
                return ApiResponse::error('Transaksi tidak ditemukan.', 404);
            }
        }

        $payment = $transaction->payment;
        $isMockPayment = $payment?->environment === 'mock'
            || PaymentSettlementService::isMockReference($payment?->gateway_reference);
        if (! $isMockPayment) {
            return ApiResponse::error(
                'QRIS ini sudah dibuat di Midtrans. Bayar lewat Midtrans QRIS Simulator (sandbox) atau scan QR asli (production).',
                409
            );
        }

        $this->settlement->settle($transaction, 'SIM-' . date('Ymd') . '-' . substr(md5($orderCode), 0, 8));

        $transaction->refresh()->load(['process', 'payment']);

        return ApiResponse::success([
            'order_code' => $transaction->order_code,
            'transaction_status' => $transaction->status,
            'payment_status' => $transaction->payment?->status,
        ], 'Simulasi pembayaran berhasil.');
    }
}
