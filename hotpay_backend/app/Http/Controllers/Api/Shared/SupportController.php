<?php

namespace App\Http\Controllers\Api\Shared;

use App\Http\Controllers\Controller;
use App\Models\Machine;
use App\Models\User;
use App\Support\ApiResponse;
use App\Support\PhoneNumber;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Laravel\Sanctum\PersonalAccessToken;

/**
 * Kontak bantuan kios & operator lapangan untuk layar Bantuan (HelpScreen).
 * Publik: tamu pun boleh meminta bantuan.
 *
 * Query opsional `order` & `location` dipakai menyusun draf pesan WhatsApp
 * (`whatsapp_url` sudah berisi ?text=... siap dibuka di aplikasi WhatsApp).
 */
class SupportController extends Controller
{
    public function show(Request $request): JsonResponse
    {
        // Nomor yang dihubungi = nomor operator di DATABASE (akun operator didaftarkan developer, bukan lewat aplikasi).
        // Bila ada beberapa operator, pilih yang aplikasinya baru saja dipakai (paling mungkin membalas cepat),
        // lalu yang terdaftar paling awal.
        $operator = $this->pickOperator();

        $machine = Machine::orderBy('machine_id')->first();

        // .env (SUPPORT_WHATSAPP / OPERATOR_PHONE) hanya cadangan bila tidak ada operator ber-nomor di database.
        $rawPhone = (string) ($operator?->phone ?: config('support.whatsapp') ?: config('support.fallback_phone') ?: '');
        $waDigits = $rawPhone !== '' ? PhoneNumber::normalize($rawPhone) : '';

        $order = trim((string) $request->query('order', ''));
        $location = trim((string) $request->query('location', ''));
        $machineText = trim(($machine?->machine_name ?? 'HotPay') . ($machine?->machine_code ? " ({$machine->machine_code})" : ''));
        $where = $location !== '' ? $location : ($machine?->location ?? $machineText);

        $message = "Halo Operator HotPay, saya mengalami kendala dispenser di {$where}"
            . ($order !== '' && $order !== '-' ? " untuk Order {$order}" : '')
            . ". ID mesin: " . ($machine?->machine_code ?? '-') . '. Mohon bantuannya.';

        return ApiResponse::success([
            'operator_name' => $operator?->full_name ?? 'Tim Operator HotPay',
            'operator_online' => $this->operatorOnline(),
            'phone' => (string) (config('support.phone') ?: $rawPhone),
            'whatsapp_number' => $waDigits,
            'whatsapp_url' => $waDigits !== ''
                ? 'https://wa.me/' . $waDigits . '?text=' . rawurlencode($message)
                : null,
            'whatsapp_message' => $message,
            'support_email' => (string) config('support.email'),
            'machine_code' => $machine?->machine_code,
            'machine_name' => $machine?->machine_name,
            'location' => $machine?->location,
        ]);
    }

    /** Operator aktif ber-nomor: yang terakhir memakai aplikasi lebih dulu, lalu id terkecil. */
    private function pickOperator(): ?User
    {
        $operators = User::operators()
            ->where('is_active', true)
            ->whereNotNull('phone')
            ->where('phone', '!=', '')
            ->orderBy('user_id')
            ->get();

        if ($operators->count() <= 1) {
            return $operators->first();
        }

        $lastSeen = PersonalAccessToken::query()
            ->where('tokenable_type', (new User)->getMorphClass())
            ->whereIn('tokenable_id', $operators->pluck('user_id'))
            ->selectRaw('tokenable_id, MAX(last_used_at) as seen')
            ->groupBy('tokenable_id')
            ->pluck('seen', 'tokenable_id');

        return $operators->sortByDesc(fn (User $u) => (string) ($lastSeen[$u->user_id] ?? ''))->first();
    }

    /** Online = ada token operator aktif yang dipakai dalam beberapa menit terakhir. */
    private function operatorOnline(): bool
    {
        $window = max(1, (int) config('support.online_window_minutes', 15));

        return PersonalAccessToken::query()
            ->where('tokenable_type', (new User)->getMorphClass())
            ->whereIn('tokenable_id', User::operators()->where('is_active', true)->select('user_id'))
            ->where('last_used_at', '>=', now()->subMinutes($window))
            ->exists();
    }
}
