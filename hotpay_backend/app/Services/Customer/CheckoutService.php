<?php

namespace App\Services\Customer;

use App\Exceptions\ApiException;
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
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Checkout pelanggan: harga SELALU dari database (bukan dari klien), stok dikunci &
 * dicadangkan, lalu QRIS dibuat lewat Midtrans.
 */
class CheckoutService
{
    public const PAYMENT_WINDOW_MINUTES = 15;

    public function __construct(
        protected MidtransService $midtrans,
        protected PaymentSettlementService $settlement,
    ) {
    }

    /**
     * Validasi pesanan sebelum checkout (KF04): pastikan mesin siap, produk aktif, dan stok mencukupi.
     *
     * @param  array{machine_id?: ?int, machine_code?: ?string, items: array<int, array{product_id: int, quantity: int}>}  $data
     * @return array{valid: bool, machine: array<string, mixed>, total_amount: int, items: array<int, array<string, mixed>>}
     *
     * @throws ApiException
     */
    public function validateOrder(array $data): array
    {
        $machine = $this->resolveMachine($data);

        if (config('hardware.require_online') && ! $machine->isOnline()) {
            throw new ApiException('Mesin sedang offline, pesanan belum dapat dibuat. Silakan coba lagi nanti.', 503);
        }

        $wanted = $this->aggregateWanted($data['items']);
        $validatedItems = [];
        $total = 0;

        foreach ($wanted as $productId => $qty) {
            $product = Product::find($productId);
            if (! $product || ! $product->is_active) {
                throw new ApiException("Produk #{$productId} tidak tersedia.", 404);
            }

            $slot = MachineSlot::where('machine_id', $machine->machine_id)
                ->where('product_id', $productId)
                ->where('is_active', true)
                ->orderByDesc('stock_qty')
                ->first();

            $available = $this->availableInSlot($slot);
            if ($available < $qty) {
                throw new ApiException("Stok {$product->product_name} tidak mencukupi (tersedia {$available}, diminta {$qty}).", 422);
            }

            $unit = (int) round((float) $product->price);
            $subtotal = $unit * $qty;
            $total += $subtotal;
            $validatedItems[] = [
                'product_id' => $product->product_id,
                'product_name' => $product->product_name,
                'slot_id' => $slot?->slot_id,
                'slot_code' => $slot?->slot_code,
                'quantity' => $qty,
                'unit_price' => $unit,
                'subtotal' => $subtotal,
                'available_stock' => $available,
            ];
        }

        return [
            'valid' => true,
            'machine' => [
                'machine_id' => $machine->machine_id,
                'machine_code' => $machine->machine_code,
                'machine_name' => $machine->machine_name,
                'location' => $machine->location,
                'is_online' => $machine->isOnline(),
            ],
            'total_amount' => $total,
            'payment_window_minutes' => self::PAYMENT_WINDOW_MINUTES,
            'items' => $validatedItems,
        ];
    }

    /**
     * @param  array{machine_id?: ?int, machine_code?: ?string, items: array<int, array{product_id: int, quantity: int}>}  $data
     * @return array{transaction: Transaction, order_code: string, total: int, charge: array, guest_token: ?string}
     *
     * @throws ApiException
     */
    public function checkout(?User $user, array $data): array
    {
        $machine = $this->resolveMachine($data);

        if (config('hardware.require_online') && ! $machine->isOnline()) {
            throw new ApiException('Mesin sedang offline, pesanan belum dapat dibuat. Silakan coba lagi nanti.', 503);
        }

        $wanted = $this->aggregateWanted($data['items']);

        $orderCode = 'TRX-' . date('Ymd') . '-' . strtoupper(Str::random(6));
        $guestToken = $user ? null : Str::random(40);
        $expiresAt = now()->addMinutes(self::PAYMENT_WINDOW_MINUTES);

        // Validasi stok + cadangkan (transaksi pending yang belum kedaluwarsa mengurangi stok tersedia).
        [$trx, $total, $midtransItems] = DB::transaction(
            fn () => $this->reserve($user, $machine, $wanted, $orderCode, $expiresAt, $guestToken)
        );

        // QRIS Midtrans (di luar transaksi DB agar tidak menahan lock saat memanggil jaringan).
        $customerDetails = $user ? [
            'first_name' => $user->full_name,
            'email' => $user->email,
            'phone' => $user->phone,
        ] : [
            'first_name' => 'Tamu HotPay',
        ];
        $charge = $this->midtrans->createQrisTransaction($orderCode, $total, $midtransItems, $customerDetails);

        if (! ($charge['success'] ?? false)) {
            $this->settlement->cancel($trx, 'failed', 'Gagal membuat QRIS: ' . ($charge['message'] ?? ''));

            // Detail penyebab (mis. Server Key salah / QRIS belum aktif) hanya ditampilkan saat APP_DEBUG=true.
            $reason = config('app.debug') && ! empty($charge['message']) ? ' (' . $charge['message'] . ')' : '';

            throw new ApiException('Pembayaran QRIS belum dapat dibuat. Silakan coba lagi sebentar lagi.' . $reason, 502);
        }

        // Kunci "dunia" pembayaran saat QR dibuat. QR palsu (mock, termasuk fallback) selalu 'mock'.
        $environment = ($charge['is_mock'] ?? false) ? 'mock' : $this->midtrans->environment();

        Payment::where('transaction_id', $trx->transaction_id)->update([
            'gateway_reference' => $charge['transaction_id'] ?? $orderCode,
            'qris_payload' => $charge['qr_string'] ?? null,
            'environment' => $environment,
        ]);
        $charge['environment'] = $environment;

        AuditLog::record(
            action: 'TRANSACTION_CREATED',
            entityType: 'transaction',
            entityId: $trx->transaction_id,
            description: "Transaksi {$orderCode}" . ($user ? '' : ' (tamu)') . " di {$machine->machine_code}, total Rp " . number_format($total, 0, ',', '.'),
            // Kolom ENUM audit_logs.actor_type hanya mengizinkan customer|operator|system.
            actorType: $user ? 'customer' : 'system',
            userId: $user?->user_id
        );

        $trx->load(['items.product', 'items.slot', 'machine', 'payment', 'process']);

        return [
            'transaction' => $trx,
            'order_code' => $orderCode,
            'total' => $total,
            'charge' => $charge,
            'guest_token' => $guestToken,
        ];
    }

    /** @return array<int, int> */
    protected function aggregateWanted(array $items): array
    {
        $wanted = [];
        foreach ($items as $row) {
            $wanted[(int) $row['product_id']] = ($wanted[(int) $row['product_id']] ?? 0) + (int) $row['quantity'];
        }

        return $wanted;
    }

    protected function availableInSlot(?MachineSlot $slot): int
    {
        if (! $slot) {
            return 0;
        }

        $reserved = (int) TransactionItem::query()
            ->where('slot_id', $slot->slot_id)
            ->whereHas('transaction', fn ($q) => $q->where('status', 'pending')->where('expired_at', '>', now()))
            ->sum('quantity');

        return max(0, (int) $slot->stock_qty - $reserved);
    }

    protected function resolveMachine(array $data): Machine
    {
        if (! empty($data['machine_id'])) {
            $machine = Machine::find($data['machine_id']);
        } elseif (! empty($data['machine_code'])) {
            $machine = Machine::where('machine_code', $data['machine_code'])->first();
        } else {
            $machine = Machine::orderBy('machine_id')->first();
        }

        if (! $machine) {
            throw new ApiException('Mesin HotPay tidak ditemukan.', 404);
        }

        return $machine;
    }

    /**
     * Kunci slot, cek stok tersedia (stok - cadangan), lalu buat transaksi, item, dan payment pending.
     * Dilempar ApiException => seluruh transaksi DB di-rollback.
     *
     * @param  array<int, int>  $wanted  product_id => qty
     * @return array{0: Transaction, 1: int, 2: array<int, array<string, mixed>>}
     */
    protected function reserve(?User $user, Machine $machine, array $wanted, string $orderCode, $expiresAt, ?string $guestToken = null): array
    {
        $lines = [];
        $midtransItems = [];
        $total = 0;

        foreach ($wanted as $productId => $qty) {
            $product = Product::find($productId);
            if (! $product || ! $product->is_active) {
                throw new ApiException("Produk #{$productId} tidak tersedia.", 404);
            }

            $slot = MachineSlot::where('machine_id', $machine->machine_id)
                ->where('product_id', $productId)
                ->where('is_active', true)
                ->orderByDesc('stock_qty')
                ->lockForUpdate()
                ->first();

            $available = $this->availableInSlot($slot);

            if ($available < $qty) {
                throw new ApiException("Stok {$product->product_name} tidak mencukupi (tersedia {$available}, diminta {$qty}).", 422);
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
            'user_id' => $user?->user_id,
            'guest_token' => $guestToken,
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
            'gateway_reference' => $orderCode,
            'payment_method' => 'QRIS',
            'amount' => $total,
            'status' => 'pending',
            'expires_at' => $expiresAt,
        ]);

        return [$trx, $total, $midtransItems];
    }
}
