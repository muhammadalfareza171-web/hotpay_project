<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\AuditLog;
use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\User;
use App\Services\Operator\NotificationService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;

/** Login/logout/profil operator. Akun operator dibuat lewat seeder, tidak ada registrasi publik. */
class AuthController extends Controller
{
    public function __construct(protected NotificationService $notifications)
    {
    }
    /** Login operator: hanya akun ber-role `operator` di database, kata sandi di-hash. */
    public function login(Request $request): JsonResponse
    {
        $data = $request->validate([
            'phone' => 'required|string',
            'password' => 'required|string',
        ]);

        $user = User::operators()->withPhone($data['phone'])->first();

        if (! $user || ! Hash::check($data['password'], (string) $user->password_hash)) {
            return ApiResponse::error('Kredensial operator tidak valid. Periksa nomor HP dan kata sandi.', 401);
        }

        if (! $user->is_active) {
            return ApiResponse::error('Akun operator dinonaktifkan.', 403);
        }

        // KF10: notifikasi yang tertunda selama operator belum masuk akun langsung tersedia.
        $this->notifications->reconcileFor($user);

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
            'partner_name' => config('operator.partner_name'),
            'status' => $user->is_active ? 'ON DUTY' : 'OFF DUTY',
            'avatar_url' => PublicUrl::make($user->avatar_url) ?: 'assets/images/operator.jpg',
            'unread_notifications_count' => $this->notifications->unreadCountFor($user),
            'assigned_kiosks' => $machines->map(function (Machine $m) {
                $online = $m->isOnline();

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
