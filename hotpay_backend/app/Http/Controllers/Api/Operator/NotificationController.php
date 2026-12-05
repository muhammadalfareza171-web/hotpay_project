<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\Notification;
use App\Services\Operator\NotificationService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Notifikasi operasional untuk operator (KF10):
 * Menampilkan notifikasi stok menipis / habis termasuk yang tertunda saat operator belum login.
 */
class NotificationController extends Controller
{
    public function __construct(protected NotificationService $notifications)
    {
    }

    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'unread_only' => 'nullable|boolean',
            'type' => 'nullable|string|in:low_stock,out_of_stock',
            'per_page' => 'nullable|integer|min:1|max:100',
        ]);

        $operator = $request->user();

        $this->notifications->reconcileFor($operator);

        $query = Notification::with(['slot.product', 'machine'])
            ->where(fn ($q) => $q->where('user_id', $operator->user_id)->orWhereNull('user_id'))
            ->when(! empty($data['unread_only']), fn ($q) => $q->where('is_read', false))
            ->when($data['type'] ?? null, fn ($q, $type) => $q->where('type', $type))
            ->orderBy('is_read')
            ->orderByDesc('created_at')
            ->orderByDesc('notification_id');

        $page = $query->paginate((int) ($data['per_page'] ?? 30));
        $unreadCount = $this->notifications->unreadCountFor($operator);

        return ApiResponse::success([
            'unread_count' => $unreadCount,
            'pending_count' => $unreadCount,
            'notifications' => $page->getCollection()->map(fn (Notification $n) => [
                'notification_id' => $n->notification_id,
                'type' => $n->type,
                'title' => $n->title,
                'message' => $n->message,
                'is_read' => (bool) $n->is_read,
                'is_pending' => ! (bool) $n->is_read,
                'created_at' => $n->created_at?->toIso8601String(),
                'read_at' => $n->read_at?->toIso8601String(),
                'snoozed_until' => $n->snoozed_until?->toIso8601String(),
                'is_snoozed' => (bool) ($n->snoozed_until && $n->snoozed_until->isFuture()),
                'machine_id' => $n->machine_id,
                'machine_code' => $n->machine?->machine_code,
                'location' => $n->machine?->location,
                'slot_id' => $n->slot_id,
                'slot_code' => $n->slot?->slot_code,
                'stock_qty' => $n->slot ? (int) $n->slot->stock_qty : null,
                'capacity' => $n->slot ? (int) $n->slot->max_capacity : null,
                'temperature' => $n->slot?->temperature !== null ? (int) $n->slot->temperature : null,
                'low_stock_threshold' => $n->slot ? (int) $n->slot->low_stock_threshold : null,
                'product_id' => $n->slot?->product_id,
                'product_name' => $n->slot?->product?->product_name,
                'image_url' => PublicUrl::make($n->slot?->product?->image_url),
                'is_out_of_stock' => $n->type === 'out_of_stock' || ($n->slot && (int) $n->slot->stock_qty === 0),
            ])->values(),
            'meta' => [
                'page' => $page->currentPage(),
                'per_page' => $page->perPage(),
                'total' => $page->total(),
                'last_page' => $page->lastPage(),
            ],
        ], 'Daftar notifikasi operasional.');
    }

    /** Data pop-up "Stok Kritis!": slot bermasalah yang belum dibaca dan tidak sedang ditunda. */
    public function critical(Request $request): JsonResponse
    {
        return ApiResponse::success(
            $this->notifications->criticalFor($request->user()),
            'Ringkasan stok kritis.'
        );
    }

    /** Tombol "Tunda 15 Menit": sembunyikan peringatan dari badge & pop-up untuk sementara. */
    public function snooze(Request $request): JsonResponse
    {
        $data = $request->validate([
            'minutes' => 'nullable|integer|min:1|max:' . (int) config('operator.snooze_max_minutes', 240),
        ]);

        if (! $this->notifications->supportsSnooze()) {
            return ApiResponse::error('Fitur tunda belum aktif di server. Jalankan: php artisan migrate', 503);
        }

        $minutes = (int) ($data['minutes'] ?? config('operator.snooze_minutes', 15));
        $count = $this->notifications->snooze($request->user(), $minutes);

        return ApiResponse::success([
            'snoozed_count' => $count,
            'minutes' => $minutes,
            'snoozed_until' => now()->addMinutes($minutes)->toIso8601String(),
            'unread_count' => $this->notifications->unreadCountFor($request->user()),
        ], "Peringatan ditunda {$minutes} menit.");
    }

    public function markRead(Request $request, int $notificationId): JsonResponse
    {
        $operator = $request->user();

        $notification = Notification::where('notification_id', $notificationId)
            ->where(fn ($q) => $q->where('user_id', $operator->user_id)->orWhereNull('user_id'))
            ->first();

        if (! $notification) {
            return ApiResponse::error('Notifikasi tidak ditemukan.', 404);
        }

        if (! $notification->is_read) {
            $notification->update([
                'is_read' => true,
                'read_at' => now(),
            ]);
        }

        return ApiResponse::success([
            'notification_id' => $notification->notification_id,
            'is_read' => true,
            'read_at' => $notification->read_at?->toIso8601String(),
            'unread_count' => $this->notifications->unreadCountFor($operator),
        ], 'Notifikasi ditandai sudah dibaca.');
    }

    public function markAllRead(Request $request): JsonResponse
    {
        $operator = $request->user();

        $updated = Notification::where(fn ($q) => $q->where('user_id', $operator->user_id)->orWhereNull('user_id'))
            ->where('is_read', false)
            ->update([
                'is_read' => true,
                'read_at' => now(),
            ]);

        return ApiResponse::success([
            'marked_count' => $updated,
            'unread_count' => 0,
        ], 'Semua notifikasi ditandai sudah dibaca.');
    }
}
