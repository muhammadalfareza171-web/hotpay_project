<?php

namespace App\Http\Controllers\Api\Shared;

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

        $conn = $m->connection();

        return ApiResponse::success([
            'machine_code' => $m->machine_code,
            'machine_name' => $m->machine_name,
            'location' => $m->location,
            'is_online' => $conn['is_online'],
            'status' => $conn['status'],
            'is_simulated' => $conn['is_simulated'],
            'last_seen_at' => $conn['last_seen_at'],
            'message' => $conn['message'],
        ]);
    }
}
