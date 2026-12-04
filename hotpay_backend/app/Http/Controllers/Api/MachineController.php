<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Machine;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;

class MachineController extends Controller
{
    /** Info kios utama (nama, lokasi, status) untuk layar konfirmasi pesanan. */
    public function primary(): JsonResponse
    {
        $m = Machine::orderBy('machine_id')->first();
        if (! $m) {
            return ApiResponse::error('Belum ada mesin terdaftar.', 404);
        }

        $online = $m->last_seen_at && $m->last_seen_at->gt(now()->subMinutes(2));

        return ApiResponse::success([
            'machine_code' => $m->machine_code,
            'machine_name' => $m->machine_name,
            'location' => $m->location,
            'is_online' => (bool) $online,
        ]);
    }
}
