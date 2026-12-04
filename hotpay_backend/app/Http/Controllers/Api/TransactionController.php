<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Resources\OrderResource;
use App\Models\AuditLog;
use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Payment;
use App\Models\Product;
use App\Models\Transaction;
use App\Models\TransactionItem;
use App\Models\User;
use App\Services\Payment\MidtransService;
use App\Services\Payment\PaymentSettlementService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class TransactionController extends Controller
{
    private const PAYMENT_WINDOW_MINUTES = 15;

    public function __construct(
        protected MidtransService $midtrans,
        protected PaymentSettlementService $settlement,
    ) {
    }

    /** Transaksi milik pengguna yang login (operator boleh melihat semua). */
    protected function findAuthorized(Request $request, string $orderCode, array $with = []): ?Transaction
    {
        $trx = Transaction::with($with)->where('order_code', $orderCode)->first();
        if (! $trx) {
            return null;
        }

        $user = $request->user();

        return ($user->role !== 'customer' || (int) $trx->user_id === (int) $user->user_id) ? $trx : null;
    }

    /**
     * Checkout: harga SELALU dari database (bukan dari klien), stok dikunci & dicadangkan,
     * lalu QRIS dibuat lewat Midtrans.
     */
    public function checkout(Request $request): JsonResponse
    {
        $data = $request->validate([
            'machine_id' => 'nullable|integer',
            'machine_code' => 'nullable|string|max:30',
            'items' => 'required|array|min:1|max:10',
            'items.*.product_id' => 'required|integer|min:1',
            'items.*.quantity' => 'required|integer|min:1|max:10',
            'items.*.slot_id' => 'nullable|integer',
        ]);

        $user = $request->user();

        // 1. Mesin
        if (! empty($data['machine_id'])) {
            $machine = Machine::find($data['machine_id']);
        } elseif (! empty($data['machine_code'])) {
            $machine = Machine::where('machine_code', $data['machine_code'])->first();
        } else {
            $machine = Machine::orderBy('machine_id')->first();
        }
        if (! $machine) {
            return ApiResponse::error('Mesin HotPay tidak ditemukan.', 404);
        }

        // Gabungkan produk yang sama agar pengecekan stok akurat.
        $wanted = [];
        foreach ($data['items'] as $row) {
            $wanted[(int) $row['product_id']] = ($wanted[(int) $row['product_id']] ?? 0) + (int) $row['quantity'];
        }

        $orderCode = 'TRX-' . date('Ymd') . '-' . strtoupper(Str::random(6));
        $expiresAt = now()->addMinutes(self::PAYMENT_WINDOW_MINUTES);
        $failure = null;
        $trx = null;
        $midtransItems = [];
        $total = 0;

        // 2. Validasi stok + cadangkan (transaksi pending yang belum kedaluwarsa mengurangi stok tersedia)
        DB::transaction(function () use ($wanted, $machine, $user, $orderCode, $expiresAt, &$failure, &$trx, &$midtransItems, &$total) {
            $lines = [];

            foreach ($wanted as $productId => $qty) {
                $product = Product::find($productId);
                if (! $product || ! $product->is_active) {
                    $failure = ["Produk #{$productId} tidak tersedia.", 404];
                    return;
                }

                $slot = MachineSlot::where('machine_id', $machine->machine_id)
                    ->where('product_id', $productId)
                    ->where('is_active', true)
                    ->orderByDesc('stock_qty')
                    ->lockForUpdate()
                    ->first();

                $reserved = $slot ? (int) TransactionItem::query()
                    ->where('slot_id', $slot->slot_id)
                    ->whereHas('transaction', fn ($q) => $q->where('status', 'pending')->where('expired_at', '>', now()))
                    ->sum('quantity') : 0;

                $available = $slot ? max(0, (int) $slot->stock_qty - $reserved) : 0;

                if ($available < $qty) {
                    $failure = ["Stok {$product->product_name} tidak mencukupi (tersedia {$available}, diminta {$qty}).", 422];
                    return;
                }

                $unit = (int) round((float) $product->price);
                $lines[] = compact('product', 'slot', 'qty', 'unit');
                $total += $unit * $qty;
                $midtransItems[] = [
                    'id' => (string) $product->product_id,
                    'price' => $unit,
                    'quantity' => $qty,
                    'name' => mb_strimwidth($product->product_name, 0, 45, '...'),
                ];
            }

            $trx = Transaction::create([
                'order_code' => $orderCode,
                'machine_id' => $machine->machine_id,
                'user_id' => $user->user_id,
                'total_amount' => $total,
                'status' => 'pending',
                'expired_at' => $expiresAt,
            ]);

            foreach ($lines as $l) {
                TransactionItem::create([
                    'transaction_id' => $trx->transaction_id,
                    'product_id' => $l['product']->product_id,
                    'slot_id' => $l['slot']->slot_id,
                    'quantity' => $l['qty'],
                    'unit_price' => $l['unit'],
                    'subtotal' => $l['unit'] * $l['qty'],
                ]);
            }

            Payment::create([
                'transaction_id' => $trx->transaction_id,
                'gateway_name' => 'Midtrans',
                'payment_method' => 'QRIS',
                'amount' => $total,
                'status' => 'pending',
                'expires_at' => $expiresAt,
            ]);
        });

        if ($failure) {
            return ApiResponse::error($failure[0], $failure[1]);
        }

        // 3. QRIS Midtrans (di luar transaksi DB agar tidak menahan lock saat memanggil jaringan)
        $charge = $this->midtrans->createQrisTransaction($orderCode, $total, $midtransItems, [
            'first_name' => $user->full_name,
            'email' => $user->email,
            'phone' => $user->phone,
        ]);

        if (! ($charge['success'] ?? false)) {
            $this->settlement->cancel($trx, 'failed', 'Gagal membuat QRIS: ' . ($charge['message'] ?? ''));

            return ApiResponse::error('Pembayaran QRIS belum dapat dibuat. Silakan coba lagi sebentar lagi.', 502);
        }

        Payment::where('transaction_id', $trx->transaction_id)->update([
            'gateway_reference' => $charge['transaction_id'] ?? $orderCode,
            'qris_payload' => $charge['qr_string'] ?? null,
        ]);

        AuditLog::record(
            action: 'TRANSACTION_CREATED',
            entityType: 'transaction',
            entityId: $trx->transaction_id,
            description: "Transaksi {$orderCode} di {$machine->machine_code}, total Rp " . number_format($total, 0, ',', '.'),
            actorType: 'customer',
            userId: $user->user_id
        );

        $trx->load(['items.product', 'items.slot', 'machine', 'payment', 'process']);

        return ApiResponse::success([
            'order_code' => $orderCode,
            'order' => new OrderResource($trx),
            'total_amount' => $total,
            'payment' => [
                'gateway' => 'Midtrans',
                'method' => 'QRIS',
                'qr_string' => $charge['qr_string'] ?? null,
                'qr_code_url' => $charge['qr_code_url'] ?? null,
                'expires_at' => $trx->expired_at->toIso8601String(),
                'expires_in_seconds' => self::PAYMENT_WINDOW_MINUTES * 60,
                'is_simulated' => (bool) ($charge['is_mock'] ?? false),
            ],
        ], 'Checkout berhasil. Silakan scan kode QRIS untuk membayar.', 201);
    }

    /** Riwayat milik pengguna yang login. */
    public function history(Request $request): JsonResponse
    {
        $filter = $request->query('filter', 'Semua');
        $search = trim((string) $request->query('q', ''));

        $query = Transaction::with(['items.product', 'items.slot', 'machine', 'payment', 'process'])
            ->where('user_id', $request->user()->user_id)
            ->latest('created_at')
            ->limit(100);

        if ($filter === 'Selesai') {
            $query->where('status', 'completed');
        } elseif ($filter === 'Diproses') {
            $query->whereIn('status', ['paid', 'processing']);
        }

        if ($search !== '') {
            $like = '%' . addcslashes($search, '%_\\') . '%';
            $query->where(function ($q) use ($like) {
                $q->where('order_code', 'LIKE', $like)
                    ->orWhereHas('items.product', fn ($p) => $p->where('product_name', 'LIKE', $like));
            });
        }

        return ApiResponse::success(OrderResource::collection($query->get()), 'Riwayat transaksi.');
    }

    /** Pesanan yang sedang dibayar/diproses mesin (untuk memulihkan layar setelah aplikasi dibuka ulang). */
    public function active(Request $request): JsonResponse
    {
        $trx = Transaction::with(['items.product', 'items.slot', 'machine', 'payment', 'process'])
            ->where('user_id', $request->user()->user_id)
            ->whereIn('status', ['paid', 'processing'])
            ->latest('created_at')
            ->first();

        return ApiResponse::success($trx ? new OrderResource($trx) : null);
    }

    public function show(Request $request, string $orderCode): JsonResponse
    {
        $trx = $this->findAuthorized($request, $orderCode, ['machine', 'items.product', 'items.slot', 'payment', 'process']);

        return $trx
            ? ApiResponse::success(new OrderResource($trx))
            : ApiResponse::error('Transaksi tidak ditemukan.', 404);
    }

    /**
     * Status pembayaran + proses mesin (di-polling Flutter).
     * Untuk pengembangan lokal yang tidak bisa menerima webhook Midtrans, status juga
     * ditanyakan langsung ke Midtrans (maks. sekali per 4 detik per order).
     */
    public function getProcessStatus(Request $request, string $orderCode): JsonResponse
    {
        $trx = $this->findAuthorized($request, $orderCode, ['process', 'payment']);
        if (! $trx) {
            return ApiResponse::error('Transaksi tidak ditemukan.', 404);
        }

        if ($trx->status === 'pending') {
            $this->syncWithGateway($trx);
            $trx->refresh()->load(['process', 'payment']);
            $this->settlement->expireIfOverdue($trx);
            $trx->refresh()->load(['process', 'payment']);
        }

        $process = $trx->process;

        return ApiResponse::success([
            'order_code' => $trx->order_code,
            'transaction_status' => $trx->status,
            'payment_status' => $trx->payment?->status ?? 'pending',
            'expires_at' => $trx->expired_at?->toIso8601String(),
            'process' => $process ? [
                'process_id' => $process->process_id,
                'status' => $process->status,
                'queued_at' => $process->queued_at,
                'heating_started_at' => $process->heating_started_at,
                'dispensed_at' => $process->dispensed_at,
                'completed_at' => $process->completed_at,
                'error_message' => $process->error_message,
            ] : null,
        ]);
    }

    protected function syncWithGateway(Transaction $trx): void
    {
        $payment = $trx->payment;
        if (! $payment || PaymentSettlementService::isMockReference($payment->gateway_reference)) {
            return;
        }
        if (! Cache::add("midtrans-check:{$trx->order_code}", 1, 4)) {
            return;
        }

        $status = $this->midtrans->checkStatus($trx->order_code);
        $txStatus = $status['transaction_status'] ?? null;
        $fraud = $status['fraud_status'] ?? null;

        if (in_array($txStatus, ['settlement', 'capture'], true) && $fraud !== 'challenge') {
            // Pastikan nominal yang dibayar sama dengan tagihan sebelum menandai lunas.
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
}
