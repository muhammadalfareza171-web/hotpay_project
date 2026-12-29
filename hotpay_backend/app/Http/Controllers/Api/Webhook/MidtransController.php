<?php

namespace App\Http\Controllers\Api\Webhook;

use App\Http\Controllers\Controller;
use App\Models\PaymentCallback;
use App\Models\Transaction;
use App\Services\Payment\MidtransService;
use App\Services\Payment\PaymentSettlementService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;

/** Webhook dari gateway pembayaran. Tanpa login; keabsahan dijamin signature_key. */
class MidtransController extends Controller
{
    public function __construct(
        protected MidtransService $midtrans,
        protected PaymentSettlementService $settlement,
    ) {
    }

    /** Webhook notifikasi Midtrans. Tanda tangan WAJIB valid; tidak ada jalur lewat. */
    public function handleCallback(Request $request): JsonResponse
    {
        $payload = $request->all();
        $orderId = (string) ($payload['order_id'] ?? '');
        $statusCode = (string) ($payload['status_code'] ?? '');
        $grossAmount = (string) ($payload['gross_amount'] ?? '');
        $signature = (string) ($payload['signature_key'] ?? '');
        $txStatus = $payload['transaction_status'] ?? null;
        $fraud = $payload['fraud_status'] ?? null;
        $gatewayRef = (string) ($payload['transaction_id'] ?? $orderId);

        if ($orderId === '' || $statusCode === '' || $grossAmount === '' || $signature === '') {
            return ApiResponse::error('Payload notifikasi tidak lengkap.', 400);
        }

        $transaction = Transaction::with('payment')->where('order_code', $orderId)->first();
        $payment = $transaction?->payment;

        $signatureValid = $this->midtrans->verifySignature($orderId, $statusCode, $grossAmount, $signature);

        $callback = PaymentCallback::create([
            'payment_id' => $payment?->payment_id,
            'gateway_reference' => $gatewayRef,
            'gateway_status' => $txStatus,
            'payload' => $payload,
            'signature_valid' => $signatureValid,
            'verification_status' => $signatureValid ? 'verified' : 'rejected',
            'note' => $signatureValid ? "Status: {$txStatus}" : 'Signature tidak cocok',
            'received_at' => now(),
        ]);

        if (! $signatureValid) {
            Log::warning("Signature callback Midtrans tidak valid untuk order {$orderId}");
            return ApiResponse::error('Invalid signature', 403);
        }

        if (! $transaction || ! $payment) {
            return ApiResponse::error('Transaction not found', 404);
        }

        if (in_array($txStatus, ['capture', 'settlement'], true)) {
            if ($fraud === 'challenge') {
                $callback->update(['note' => 'Menunggu review fraud', 'processed_at' => now()]);
                return ApiResponse::success(null, 'Menunggu review fraud');
            }

            // Nominal yang dilaporkan gateway harus sama dengan tagihan.
            if ((int) round((float) $grossAmount) !== (int) round((float) $transaction->total_amount)) {
                $callback->update(['verification_status' => 'rejected', 'note' => 'Nominal tidak sesuai tagihan', 'processed_at' => now()]);
                Log::warning("Nominal callback tidak sesuai untuk order {$orderId}: {$grossAmount}");
                return ApiResponse::error('Amount mismatch', 422);
            }

            $settled = $this->settlement->settle($transaction, $gatewayRef);
            $freshStatus = $transaction->fresh()->status;
            if (! $settled && in_array($freshStatus, ['cancelled', 'failed', 'expired'], true)) {
                $callback->update(['note' => "Status: {$txStatus} (perlu ditinjau / refund)", 'processed_at' => now()]);

                return ApiResponse::success(null, 'Pembayaran diterima pada pesanan tidak aktif dan perlu ditinjau untuk refund.');
            }
        } elseif (in_array($txStatus, ['deny', 'cancel'], true)) {
            $this->settlement->cancel($transaction, 'cancelled', 'Notifikasi gateway: ' . $txStatus);
        } elseif ($txStatus === 'expire') {
            $this->settlement->cancel($transaction, 'expired', 'Notifikasi gateway: expire');
        }

        $callback->update(['processed_at' => now()]);

        return ApiResponse::success(null, 'Callback processed successfully');
    }
}
