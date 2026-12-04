<?php

namespace App\Http\Resources;

use App\Models\Transaction;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Support\Facades\DB;

class UserResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        $name = trim($this->full_name ?? 'Pelanggan');
        $words = preg_split('/\s+/', $name);
        $initials = count($words) >= 2
            ? mb_strtoupper(mb_substr($words[0], 0, 1) . mb_substr($words[1], 0, 1))
            : mb_strtoupper(mb_substr($name, 0, 2));

        // Sama persis dengan filter riwayat (OrderController::history).
        $paidStatuses = Transaction::PAID_STATUSES;

        $totalOrders = Transaction::where('user_id', $this->user_id)
            ->whereIn('status', $paidStatuses)
            ->count();

        $favorite = DB::table('transaction_items')
            ->join('transactions', 'transaction_items.transaction_id', '=', 'transactions.transaction_id')
            ->join('products', 'transaction_items.product_id', '=', 'products.product_id')
            ->where('transactions.user_id', $this->user_id)
            ->whereIn('transactions.status', $paidStatuses)
            ->select('products.product_name', DB::raw('SUM(transaction_items.quantity) as qty'))
            ->groupBy('products.product_name')
            ->orderByDesc('qty')
            ->first();

        return [
            'id' => '#SB-' . str_pad((string) $this->user_id, 5, '0', STR_PAD_LEFT),
            'user_id' => $this->user_id,
            'name' => $this->full_name,
            'phone' => $this->phone,
            'needs_phone' => blank($this->phone), // akun Google yang belum menautkan nomor WA
            'has_google' => filled($this->google_id),
            'email' => $this->email,
            'initials' => $initials,
            'totalOrders' => $totalOrders,
            'favoriteMenu' => $favorite?->product_name,
            'isEmailVerified' => (bool) $this->is_verified,
            'role' => $this->role,
            'avatar_url' => PublicUrl::make($this->avatar_url),
        ];
    }
}
