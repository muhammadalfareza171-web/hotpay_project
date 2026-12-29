<?php

use App\Http\Controllers\Api\Operator\AuthController;
use App\Http\Controllers\Api\Operator\DashboardController;
use App\Http\Controllers\Api\Operator\InventoryController;
use App\Http\Controllers\Api\Operator\MenuController;
use App\Http\Controllers\Api\Operator\MenuDraftController;
use App\Http\Controllers\Api\Operator\NotificationController;
use App\Http\Controllers\Api\Operator\OrderController;
use App\Http\Controllers\Api\Operator\PaymentIssueController;
use App\Http\Controllers\Api\Operator\ProductStatusController;
use App\Http\Controllers\Api\Operator\ProfileController;
use App\Http\Controllers\Api\Operator\RevenueController;
use App\Http\Controllers\Api\Operator\SettingsController;
use App\Http\Controllers\Api\Operator\StockMovementController;
use Illuminate\Support\Facades\Route;

/*
| Sisi operator. Akun operator dibuat lewat seeder (tidak ada registrasi publik).
*/

Route::post('/operator/login', [AuthController::class, 'login'])->middleware('throttle:login');

// ---- Perlu login sebagai operator: token pelanggan ditolak (403) ----
Route::middleware(['auth:sanctum', 'role:operator'])->group(function () {
    Route::get('/dashboard/operator', [DashboardController::class, 'index']);

    Route::prefix('operator')->group(function () {
        Route::post('/logout', [AuthController::class, 'logout']);
        Route::get('/profile', [AuthController::class, 'profile']);

        Route::get('/alerts', [InventoryController::class, 'alerts']);
        Route::get('/notifications', [NotificationController::class, 'index']);
        Route::get('/notifications/critical', [NotificationController::class, 'critical']);
        Route::post('/notifications/snooze', [NotificationController::class, 'snooze']);
        Route::post('/notifications/{notificationId}/read', [NotificationController::class, 'markRead'])->whereNumber('notificationId');
        Route::post('/notifications/read-all', [NotificationController::class, 'markAllRead']);

        Route::get('/slots', [InventoryController::class, 'slots']);
        Route::put('/slots/{slotId}', [InventoryController::class, 'updateSlot'])->whereNumber('slotId');
        Route::put('/slots/{slotId}/stock', [InventoryController::class, 'updateStock'])->whereNumber('slotId');
        Route::post('/slots/{slotId}/stock', [InventoryController::class, 'updateStock'])->whereNumber('slotId');
        Route::post('/slots/swap', [InventoryController::class, 'swapSlots']);

        Route::get('/inventory', [InventoryController::class, 'inventory']);
        Route::post('/restock', [InventoryController::class, 'restock']);

        Route::get('/revenue', [RevenueController::class, 'index']);
        Route::get('/revenue/export', [RevenueController::class, 'export']);

        Route::get('/products', [MenuController::class, 'index']);
        Route::post('/product/add', [MenuController::class, 'store']);
        Route::post('/product/update/{product_id}', [MenuController::class, 'update'])->whereNumber('product_id');
        Route::put('/product/update/{product_id}', [MenuController::class, 'update'])->whereNumber('product_id');
        Route::delete('/product/{product_id}', [MenuController::class, 'destroy'])->whereNumber('product_id');
        // Pengaturan target pendapatan (garis target di grafik)
        Route::get('/settings/targets', [SettingsController::class, 'targets']);
        Route::put('/settings/targets', [SettingsController::class, 'updateTargets']);

        // Draf menu baru (belum aktif, belum memakai slot)
        Route::get('/drafts', [MenuDraftController::class, 'index']);
        Route::post('/drafts', [MenuDraftController::class, 'store']);
        Route::post('/drafts/{draft_id}', [MenuDraftController::class, 'update'])->whereNumber('draft_id');
        Route::delete('/drafts/{draft_id}', [MenuDraftController::class, 'destroy'])->whereNumber('draft_id');
        Route::post('/drafts/{draft_id}/publish', [MenuDraftController::class, 'publish'])->whereNumber('draft_id');

        Route::post('/product/{product_id}/toggle', [ProductStatusController::class, 'toggle'])->whereNumber('product_id');

        // Pemantauan pesanan, ekspor, pembayaran bermasalah, + kendali manual proses mesin
        Route::get('/payments/issues', [PaymentIssueController::class, 'index']);
        Route::get('/orders', [OrderController::class, 'index']);
        Route::get('/orders/export', [OrderController::class, 'export']);
        Route::get('/orders/{orderCode}', [OrderController::class, 'show']);
        Route::post('/orders/{orderCode}/process', [OrderController::class, 'control']);

        Route::get('/stock-movements', [StockMovementController::class, 'index']);

        Route::put('/profile', [ProfileController::class, 'update']);
        Route::post('/profile/avatar', [ProfileController::class, 'updateAvatar']);
        Route::post('/password', [ProfileController::class, 'changePassword']);
    });
});
