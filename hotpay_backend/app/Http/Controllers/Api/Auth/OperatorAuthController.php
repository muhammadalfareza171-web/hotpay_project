<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\AuditLog;
use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\User;
use App\Services\Whatsapp\FonnteService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;

class OperatorAuthController extends Controller
{
    public function __construct(protected FonnteService $fonnte)
    {
    }

    /** Login operator: hanya akun ber-role `operator` di database, kata sandi di-hash. */
    public function login(Request $request): JsonResponse
    {
        $data = $request->validate([
            'phone' => 'required|string',
            'password' => 'required|string',
        ]);

        $p62 = $this->fonnte->formatPhoneNumber($data['phone']);
        $user = User::where('role', 'operator')
            ->whereIn('phone', array_unique([$data['phone'], $p62, '0' . substr($p62, 2), '+' . $p62]))
            ->first();

        if (! $user || ! Hash::check($data['password'], (string) $user->password_hash)) {
            return ApiResponse::error('Kredensial operator tidak valid. Periksa nomor HP dan kata sandi.', 401);
        }

        if (! $user->is_active) {
            return ApiResponse::error('Akun operator dinonaktifkan.', 403);
        }

        AuditLog::record(
            action: 'OPERATOR_LOGIN',
            entityType: 'user',
            entityId: $user->user_id,
            description: "Operator {$user->full_name} berhasil login",
            actorType: 'operator',
            userId: $user->user_id
        );

        return ApiResponse::success([
            'token' => $user->createToken('operator-app', ['operator'])->plainTextToken,
            'operator' => $this->payload($user),
        ], 'Login operator berhasil.');
    }

    public function profile(Request $request): JsonResponse
    {
        return ApiResponse::success($this->payload($request->user()));
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()?->delete();

        return ApiResponse::success(null, 'Operator telah keluar.');
    }

    protected function payload(User $user): array
    {
        $machines = Machine::orderBy('machine_id')->get();

        return [
            'id_operator' => "#OP-{$user->user_id}",
            'user_id' => $user->user_id,
            'name' => $user->full_name,
            'email' => $user->email,
            'phone' => $user->phone,
            'role' => 'Operator',
            'status' => $user->is_active ? 'ON DUTY' : 'OFF DUTY',
            'avatar_url' => PublicUrl::make($user->avatar_url) ?: 'assets/images/operator.jpg',
            'assigned_kiosks' => $machines->map(function (Machine $m) {
                $online = $m->last_seen_at && $m->last_seen_at->gt(now()->subMinutes(2));

                return [
                    'kiosk_id' => $m->machine_code,
                    'name' => $m->machine_name,
                    'location' => $m->location,
                    'status' => $online ? 'Online' : 'Offline',
                    'capacity_current' => (int) MachineSlot::where('machine_id', $m->machine_id)->sum('stock_qty'),
                    'capacity_max' => (int) MachineSlot::where('machine_id', $m->machine_id)->sum('max_capacity'),
                ];
            })->values(),
        ];
    }
}
