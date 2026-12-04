<?php

use App\Http\Controllers\Api\Shared\MachineController;
use App\Http\Controllers\Api\Shared\MediaController;
use App\Http\Controllers\Api\Shared\ProductController;
use App\Http\Controllers\Api\Shared\SplashController;
use App\Http\Controllers\Api\Shared\SupportController;
use Illuminate\Support\Facades\Route;

/*
| Publik: bisa diakses tamu, pelanggan, maupun operator.
*/

Route::get('/health', fn () => response()->json(['status' => 'healthy', 'timestamp' => now()->toIso8601String()]));

Route::get('/machines/primary', [MachineController::class, 'primary']);
Route::get('/splash/carousel', [SplashController::class, 'getCarouselData']);
Route::get('/products', [ProductController::class, 'index']);
Route::get('/products/{id}', [ProductController::class, 'show'])->whereNumber('id');
Route::get('/support', [SupportController::class, 'show']);

// Gambar unggahan (foto profil & menu). Lihat MediaController.
Route::get('/media/{path}', [MediaController::class, 'show'])->where('path', '.*');
