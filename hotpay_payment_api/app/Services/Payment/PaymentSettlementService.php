<?php

namespace App\Services\Payment;

use App\Models\AuditLog;
use App\Models\MachineSlot;
use App\Models\Payment;
use App\Models\StockMovement;
use App\Models\Transaction;
use App\Services\Hardware\HardwareTriggerService;
use App\Services\Operator\NotificationService;
use App\Services\Whatsapp\FonnteService;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

/**
 * Satu-satunya tempat transaksi ditandai "dibayar".
 * Dipakai oleh webhook Midtrans, polling/sync status gateway,
 * dan endpoint simulasi lokal. Aman dipanggil berulang (idempoten).
 */
class PaymentSettlementService
{
    /** Action audit log untuk pembayaran masuk pada pesanan yang tidak bisa diproses (perlu refund). */
    public const ISSUE_ACTION = 'PAYMENT_NEEDS_REFUND';

    public function __construct(
        protected HardwareTriggerService $hardware,
        protected FonnteService $fonnte,
        protected NotificationService $notifications,
    ) {
    }

    public static function isMockReference(?string $ref): bool
    {
        return $ref !== null && str_starts_with($ref, 'MIDTRANS-MOCK-');
    }

    /** @return bool true bila pemanggilan ini yang menyelesaikan pembayaran */
    public function settle(Transaction $transaction, string $gatewayRef): bool
    {
        $settledNow = false;

        DB::transaction(function () use ($transaction, $gatewayRef, &$settledNow) {
            /** @var Transaction|null $trx */
            $trx = Transaction::whereKey($transaction->transaction_id)->lockForUpdate()->first();

            if (! $trx) {
                return;
            }

            // Sudah dibayar / diproses / selesai -> abaikan (callback Midtrans bisa datang berulang).
            if (in_array($trx->status, Transaction::PAID_STATUSES, true)) {
                return;
            }

            // 'cancelled' & 'failed' tidak boleh dihidupkan kembali.
            // Catat ke audit log sebagai isu pembayaran agar operator menindaklanjuti refund.
            if (! in_array($trx->status, ['pending', 'expired'], true)) {
                AuditLog::record(
                    action: self::ISSUE_ACTION,
                    entityType: 'transaction',
                    entityId: $trx->transaction_id,
                    description: "Pembayaran {$gatewayRef} diterima untuk order {$trx->order_code} yang berstatus '{$trx->status}'. Perlu verifikasi refund.",
                    actorType: 'system'
                );
                Log::warning("Pembayaran masuk pada order non-aktif {$trx->order_code} (status: {$trx->status}, ref: {$gatewayRef}).");

                return;
            }

            $payment = Payment::where('transaction_id', $trx->transaction_id)->lockForUpdate()->first();
            $payment?->update([
                'status' => 'paid',
                'paid_at' => now(),
                'gateway_reference' => $gatewayRef,
            ]);

            $trx->update(['status' => 'paid', 'paid_at' => now()]);

            foreach ($trx->items()->get() as $item) {
                $slot = MachineSlot::whereKey($item->slot_id)->lockForUpdate()->first();
                if (! $slot) {
                    continue;
                }

                $before = (int) $slot->stock_qty;
                $after = max(0, $before - (int) $item->quantity);
                $slot->update(['stock_qty' => $after, 'updated_at' => now()]);

                StockMovement::create([
                    'slot_id' => $slot->slot_id,
                    'transaction_id' => $trx->transaction_id,
                    'user_id' => $trx->user_id,
                    'movement_type' => 'sale',
                    'qty_change' => -$item->quantity,
                    'stock_before' => $before,
                    'stock_after' => $after,
                    'note' => "Penjualan {$trx->order_code}",
                    'created_at' => now(),
                ]);

                // Simpan notifikasi stok menipis / habis termasuk saat operator belum login.
                $this->notifications->syncSlotStockNotification($slot->fresh());
            }

            AuditLog::record(
                action: 'PAYMENT_SETTLED',
                entityType: 'payment',
                entityId: $payment?->payment_id,
                description: "Pembayaran {$gatewayRef} terverifikasi untuk order {$trx->order_code}",
                actorType: 'system'
            );

            $settledNow = true;
        });

        if ($settledNow) {
            $this->afterSettlement($transaction->fresh(['machine', 'user', 'items.product', 'items.slot']));
        }

        return $settledNow;
    }

    /** Efek samping di luar transaksi DB: kegagalan hardware/WhatsApp tidak boleh membatalkan pembayaran. */
    protected function afterSettlement(Transaction $trx): void
    {
        try {
            $this->hardware->triggerHeatingAndDispense($trx);
        } catch (\Throwable $e) {
            Log::error("Trigger hardware gagal untuk {$trx->order_code}: " . $e->getMessage());
        }

        try {
            if ($trx->user?->phone) {
                $names = $trx->items->map(fn ($i) => $i->product?->product_name)->filter()->implode(', ');
                $this->fonnte->sendOrderReceipt(
                    $trx->user->phone,
                    $trx->order_code,
                    (float) $trx->total_amount,
                    $trx->machine?->machine_code ?? '-',
                    $names !== '' ? $names : 'Makanan Panas'
                );
            }
        } catch (\Throwable $e) {
            Log::error("Kirim struk WhatsApp gagal untuk {$trx->order_code}: " . $e->getMessage());
        }
    }

    /** Tandai kedaluwarsa bila batas waktu lewat dan belum dibayar. */
    public function expireIfOverdue(Transaction $trx): void
    {
        if ($trx->status === 'pending' && $trx->expired_at && $trx->expired_at->isPast()) {
            $trx->update(['status' => 'expired']);
            Payment::where('transaction_id', $trx->transaction_id)
                ->where('status', 'pending')
                ->update(['status' => 'expired']);
        }
    }

    public function cancel(Transaction $trx, string $paymentStatus = 'cancelled', string $reason = ''): void
    {
        if ($trx->status !== 'pending') {
            return;
        }

        $trx->update(['status' => $paymentStatus]);
        Payment::where('transaction_id', $trx->transaction_id)
            ->where('status', 'pending')
            ->update(['status' => $paymentStatus]);

        AuditLog::record(
            action: 'PAYMENT_' . strtoupper($paymentStatus),
            entityType: 'transaction',
            entityId: $trx->transaction_id,
            description: "Order {$trx->order_code}: {$paymentStatus}" . ($reason ? " ({$reason})" : ''),
            actorType: 'system'
        );
    }
}
