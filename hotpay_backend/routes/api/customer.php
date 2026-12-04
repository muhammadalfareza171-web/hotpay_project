<?php

use App\Http\Controllers\Api\Customer\AuthController;
use App\Http\Controllers\Api\Customer\GoogleAuthController;
use App\Http\Controllers\Api\Customer\OrderController;
use App\Http\Controllers\Api\Customer\PaymentSimulationController;
use App\Http\Controllers\Api\Customer\PhoneController;
use App\Http\Controllers\Api\Customer\ProfileController;
use Illuminate\Support\Facades\Route;

/*
| Sisi pelanggan.
*/

// ---- Auth (publik): registrasi, OTP WhatsApp (Fonnte), login, Google, reset sandi ----
Route::prefix('auth')->group(function () {
    Route::post('/register', [AuthController::class, 'register'])->middleware('throttle:otp');
    Route::post('/otp/send', [AuthController::class, 'sendOtp'])->middleware('throttle:otp');
    Route::post('/otp/verify', [AuthController::class, 'verifyOtp'])->middleware('throttle:otp');
    Route::post('/login', [AuthController::class, 'login'])->middleware('throttle:login');
    Route::post('/google', [GoogleAuthController::class, 'login'])->middleware('throttle:login');
    Route::post('/forgot-password', [AuthController::class, 'forgotPassword'])->middleware('throttle:otp');
    Route::post('/reset-password', [AuthController::class, 'resetPassword'])->middleware('throttle:otp');
});

// ---- Pembelian dasar boleh sebagai tamu ATAU pelanggan login (KF12), token operator ditolak (403) ----
Route::middleware('customer.optional')->group(function () {
    Route::post('/transactions/validate', [OrderController::class, 'validateCheckout']);
    Route::post('/transactions', [OrderController::class, 'checkout']);
    Route::get('/transactions/{orderCode}', [OrderController::class, 'show']);
    Route::get('/transactions/{orderCode}/process-status', [OrderController::class, 'processStatus']);
    Route::post('/transactions/{orderCode}/cancel', [OrderController::class, 'cancel']);
    Route::post('/transactions/{orderCode}/acknowledge', [OrderController::class, 'acknowledge']);
    Route::post('/transactions/{orderCode}/email-receipt', [OrderController::class, 'emailReceipt'])->middleware('throttle:6,1');

    // Hanya berfungsi di non-production (lihat PaymentSimulationController)
    Route::post('/payments/simulate-success/{orderCode}', [PaymentSimulationController::class, 'simulatePaymentSuccess']);
});

// ---- Perlu login sebagai pelanggan: token operator ditolak (403), tamu ditolak (401) ----
Route::middleware(['auth:sanctum', 'role:customer'])->group(function () {
    Route::post('/auth/logout', [AuthController::class, 'logout']);

    Route::get('/user/profile', [ProfileController::class, 'show']);
    Route::put('/user/profile', [ProfileController::class, 'update']);
    Route::post('/user/profile', [ProfileController::class, 'update']); // multipart (foto)

    // Melengkapi akun Google: tautkan nomor WhatsApp (OTP) + kata sandi opsional
    Route::post('/user/phone/otp', [PhoneController::class, 'sendOtp'])->middleware('throttle:otp');
    Route::post('/user/phone/verify', [PhoneController::class, 'verify'])->middleware('throttle:otp');

    Route::get('/orders/history', [OrderController::class, 'history']);
    Route::get('/orders/active', [OrderController::class, 'active']);
});
