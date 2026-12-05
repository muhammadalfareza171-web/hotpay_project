<?php

namespace App\Http\Controllers\Api\Customer;

use App\Http\Controllers\Controller;
use App\Mail\ReceiptMail;
use App\Http\Resources\OrderResource;
use App\Models\Transaction;
use App\Services\Customer\CheckoutService;
use App\Services\Hardware\HardwareTriggerService;
use App\Services\Hardware\ProcessProgressService;
use App\Services\Payment\MidtransService;
use App\Services\Payment\PaymentSettlementService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\RateLimiter;

/** Checkout, riwayat, dan status pesanan milik pelanggan yang sedang login. */
class OrderController extends Controller
{
    private const RELATIONS = ['items.product', 'items.slot', 'machine', 'payment', 'process'];

    public function __construct(
        protected CheckoutService $checkoutService,
        protected MidtransService $midtrans,
        protected PaymentSettlementService $settlement,
        protected ProcessProgressService $progress,
        protected HardwareTriggerService $hardware,
    ) {
    }

    /**
     * Transaksi milik pelanggan yang login ATAU milik tamu dengan X-Guest-Token yang cocok.
     * Milik orang lain dianggap tidak ada (404).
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

    /** Validasi pesanan sebelum checkout (KF04). */
    public function validateCheckout(Request $request): JsonResponse
    {
        $data = $request->validate([
            'machine_id' => 'nullable|integer',
            'machine_code' => 'nullable|string|max:30',
            'items' => 'required|array|min:1|max:10',
            'items.*.product_id' => 'required|integer|min:1',
            'items.*.quantity' => 'required|integer|min:1|max:10',
            'items.*.slot_id' => 'nullable|integer',
        ]);

        return ApiResponse::success(
            $this->checkoutService->validateOrder($data),
            'Pesanan valid dan siap untuk pembayaran.'
        );
    }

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
        $result = $this->checkoutService->checkout($user, $data);
        $trx = $result['transaction'];
        $charge = $result['charge'];

        $payload = [
            'order_code' => $result['order_code'],
            'order' => new OrderResource($trx),
            'total_amount' => $result['total'],
            'is_guest' => $user === null,
            'payment' => [
                'gateway' => 'Midtrans',
                'method' => 'QRIS',
                'qr_string' => $charge['qr_string'] ?? null,
                'qr_code_url' => $charge['qr_code_url'] ?? null,
                'expires_at' => $trx->expired_at->toIso8601String(),
                'expires_in_seconds' => CheckoutService::PAYMENT_WINDOW_MINUTES * 60,
                'environment' => $charge['environment'] ?? 'mock',
                // Tombol simulasi lokal hanya untuk QR mock. Sandbox dibayar lewat Midtrans Simulator.
                'is_simulated' => ($charge['environment'] ?? 'mock') === 'mock',
            ],
        ];

        if ($result['guest_token']) {
            $payload['guest_token'] = $result['guest_token'];
            $payload['login_hint'] = 'Masuk ke akun HotPay untuk menyimpan riwayat transaksi dan e-struk Anda.';
        }

        return ApiResponse::success($payload, 'Checkout berhasil. Silakan scan kode QRIS untuk membayar.', 201);
    }

    /**
     * Riwayat milik pengguna yang login.
     * Hanya pesanan yang sudah dibayar (paid / processing / completed): tagihan QRIS yang
     * kedaluwarsa atau dibatalkan bukan "pesanan", dan harus sama dengan angka "Total Pesanan"
     * di profil (lihat UserResource).
     */
    public function history(Request $request): JsonResponse
    {
        $filter = $request->query('filter', 'Semua');
        $search = trim((string) $request->query('q', ''));

        $query = Transaction::with(self::RELATIONS)
            ->where('user_id', $request->user()->user_id)
            ->whereIn('status', Transaction::PAID_STATUSES)
            ->latest('created_at')
            ->latest('transaction_id')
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
        $trx = Transaction::with(self::RELATIONS)
            ->where('user_id', $request->user()->user_id)
            ->whereIn('status', ['paid', 'processing'])
            // Makanan yang sudah siap lebih dari 10 menit dianggap sudah diambil: tidak "aktif" selamanya.
            ->whereDoesntHave('process', fn ($q) => $q
                ->where('status', 'ready_for_pickup')
                ->where('dispensed_at', '<', now()->subMinutes(10)))
            ->latest('created_at')
            ->first();

        if ($trx?->process) {
            $before = $trx->process->status;
            if ($this->progress->advance($trx->process)->status !== $before) {
                // Pesanan baru saja selesai: tidak lagi "aktif".
                $trx->refresh()->load(self::RELATIONS);
                if (! in_array($trx->status, ['paid', 'processing'], true)) {
                    $trx = null;
                }
            }
        }

        return ApiResponse::success($trx ? new OrderResource($trx) : null);
    }

    /**
     * Pelanggan menekan SELESAI setelah mengambil makanan: pesanan ditutup di server
     * sehingga tidak lagi dianggap aktif (dan layar "Pesanan Selesai" tidak muncul berulang).
     */
    public function acknowledge(Request $request, string $orderCode): JsonResponse
    {
        $trx = $this->findOwned($request, $orderCode, ['process']);
        if (! $trx) {
            return ApiResponse::error('Transaksi tidak ditemukan.', 404);
        }

        if ($trx->status !== 'completed') {
            $process = $trx->process;
            if (! $process || ! in_array($process->status, ['ready_for_pickup', 'completed'], true)) {
                return ApiResponse::error('Makanan belum siap diambil.', 409);
            }
            if ($process->status === 'ready_for_pickup') {
                $this->hardware->updateProcessStatus($process->process_id, 'completed');
            }
            if ($trx->fresh()->status !== 'completed') {
                $trx->update(['status' => 'completed']);
            }
        }

        return ApiResponse::success(new OrderResource($trx->fresh(self::RELATIONS)), 'Pesanan selesai.');
    }

    /** Pelanggan membatalkan pesanan yang belum dibayar (mis. menutup halaman QRIS). */
    public function cancel(Request $request, string $orderCode): JsonResponse
    {
        $trx = $this->findOwned($request, $orderCode, ['payment', 'process']);
        if (! $trx) {
            return ApiResponse::error('Transaksi tidak ditemukan.', 404);
        }
        if ($trx->status !== 'pending') {
            return ApiResponse::error("Pesanan tidak dapat dibatalkan karena berstatus {$trx->status}.", 409);
        }

        $payment = $trx->payment;
        if ($payment
            && ! PaymentSettlementService::isMockReference($payment->gateway_reference)
            && $this->midtrans->hasValidCredentials()) {
            // Batalkan juga di Midtrans agar QR tidak bisa dibayar setelah pesanan dibatalkan.
            $result = $this->midtrans->cancelTransaction($trx->order_code);
            if (! in_array((string) ($result['status_code'] ?? ''), ['200', '404'], true)) {
                $this->syncWithGateway($trx);
                $trx->refresh();
                if ($trx->status !== 'pending') {
                    return ApiResponse::error('Pembayaran sudah diterima, pesanan tidak dapat dibatalkan.', 409);
                }

                return ApiResponse::error('Gagal membatalkan pembayaran di gateway. Silakan coba lagi.', 502);
            }
        }

        $this->settlement->cancel($trx, 'cancelled', 'Dibatalkan oleh pelanggan');

        return ApiResponse::success(new OrderResource($trx->fresh(self::RELATIONS)), 'Pesanan dibatalkan.');
    }

    /**
     * Kirim e-struk ke email BEBAS pilihan pelanggan / tamu (bukan hanya email akunnya).
     * Dikirim langsung dari server lewat SMTP (sinkron), jadi hasilnya pasti diketahui:
     * 200 = sudah diserahkan ke server email, selain itu = gagal dengan alasan jelas.
     * Hanya untuk pesanan milik sendiri yang sudah dibayar.
     */
    public function emailReceipt(Request $request, string $orderCode): JsonResponse
    {
        // Rapikan isian: spasi di ujung / huruf kapital tidak boleh membuat email dianggap salah.
        $request->merge(['email' => strtolower(trim((string) $request->input('email', '')))]);

        $data = $request->validate([
            'email' => ['required', 'email:rfc', 'max:190'],
        ], [
            'email.required' => 'Alamat email wajib diisi.',
            'email.email' => 'Alamat email tidak valid. Contoh: nama@email.com',
            'email.max' => 'Alamat email terlalu panjang.',
        ]);

        $trx = $this->findOwned($request, $orderCode, self::RELATIONS);
        if (! $trx) {
            return ApiResponse::error('Transaksi tidak ditemukan.', 404);
        }
        if (! in_array($trx->status, Transaction::PAID_STATUSES, true)) {
            return ApiResponse::error('E-struk hanya tersedia untuk pesanan yang sudah dibayar.', 409);
        }

        // Batas kirim per pesanan (5x / jam) agar endpoint ini tidak bisa dipakai membanjiri inbox orang lain.
        $limitKey = 'receipt-mail:' . $trx->order_code;
        if (RateLimiter::tooManyAttempts($limitKey, 5)) {
            return ApiResponse::error('E-struk untuk pesanan ini sudah terlalu sering dikirim. Coba lagi dalam beberapa menit.', 429);
        }

        try {
            Mail::to($data['email'])->send(new ReceiptMail($trx));
        } catch (\Throwable $e) {
            $reason = $e->getMessage();
            Log::error("Kirim e-struk email gagal untuk {$trx->order_code} ke {$data['email']}: {$reason}");

            return ApiResponse::error($this->mailFailureMessage($reason), 502);
        }

        RateLimiter::hit($limitKey, 3600);
        Log::info("E-struk {$trx->order_code} terkirim ke {$data['email']}.");

        return ApiResponse::success(null, 'E-struk terkirim ke ' . $data['email'] . '.');
    }

    /**
     * Pesan error untuk aplikasi. Pelanggan cukup tahu "email belum bisa dikirim";
     * saat APP_DEBUG=true (pengembangan) alasan teknisnya ikut ditampilkan agar mudah diperbaiki.
     */
    protected function mailFailureMessage(string $reason): string
    {
        $message = 'E-struk gagal dikirim karena layanan email sedang bermasalah. Silakan coba lagi nanti.';

        if (! config('app.debug')) {
            return $message;
        }

        $lower = strtolower($reason);
        $hint = match (true) {
            str_contains($lower, 'failed to authenticate'), str_contains($lower, '535') => 'login SMTP ditolak: periksa MAIL_USERNAME dan MAIL_PASSWORD (Gmail wajib App Password)',
            str_contains($lower, 'connection could not be established'), str_contains($lower, 'timed out'), str_contains($lower, 'getaddrinfo') => 'server SMTP tidak terjangkau: periksa MAIL_HOST, MAIL_PORT, dan koneksi internet server',
            str_contains($lower, 'does not comply with addr-spec'), str_contains($lower, 'address') => 'alamat pengirim / penerima ditolak: periksa MAIL_FROM_ADDRESS',
            default => mb_substr($reason, 0, 160),
        };

        return $message . " [debug: {$hint}]";
    }

    public function show(Request $request, string $orderCode): JsonResponse
    {
        $trx = $this->findOwned($request, $orderCode, self::RELATIONS);

        return $trx
            ? ApiResponse::success(new OrderResource($trx))
            : ApiResponse::error('Transaksi tidak ditemukan.', 404);
    }

    /**
     * Status pembayaran + proses mesin (di-polling Flutter).
     * Untuk pengembangan lokal yang tidak bisa menerima webhook Midtrans, status juga
     * ditanyakan langsung ke Midtrans (maks. sekali per 4 detik per order).
     */
    public function processStatus(Request $request, string $orderCode): JsonResponse
    {
        $trx = $this->findOwned($request, $orderCode, ['process', 'payment']);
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

        // Mesin tidak terhubung -> server memajukan status proses berdasarkan waktu.
        if ($process) {
            $before = $process->status;
            $process = $this->progress->advance($process);
            if ($process->status !== $before) {
                $trx->refresh()->load(['process', 'payment']);
                $process = $trx->process;
            }
        }

        return ApiResponse::success([
            'order_code' => $trx->order_code,
            'transaction_status' => $trx->status,
            'payment_status' => $trx->payment?->status ?? 'pending',
            'expires_at' => $trx->expired_at?->toIso8601String(),
            'process' => $process ? array_merge([
                'process_id' => $process->process_id,
                'status' => $process->status,
                'queued_at' => $process->queued_at,
                'heating_started_at' => $process->heating_started_at,
                'dispensed_at' => $process->dispensed_at,
                'completed_at' => $process->completed_at,
                'error_message' => $process->error_message,
            ], ProcessProgressService::describe($process)) : null,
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
