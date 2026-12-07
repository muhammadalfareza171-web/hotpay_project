<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\AuditLog;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Pengaturan yang boleh diubah operator dari aplikasi. */
class SettingsController extends Controller
{
    private const PERIODS = ['daily', 'weekly', 'monthly'];

    public function targets(): JsonResponse
    {
        return ApiResponse::success($this->current(), 'Target pendapatan.');
    }

    /** Ubah target pendapatan. Nilai 0 = target disembunyikan dari grafik. */
    public function updateTargets(Request $request): JsonResponse
    {
        $data = $request->validate([
            'daily' => 'required|integer|min:0|max:1000000000',
            'weekly' => 'required|integer|min:0|max:1000000000',
            'monthly' => 'required|integer|min:0|max:1000000000',
        ], [
            '*.integer' => 'Target harus berupa angka bulat.',
            '*.min' => 'Target tidak boleh negatif.',
            '*.max' => 'Target terlalu besar.',
        ]);

        $before = $this->current();
        foreach (self::PERIODS as $p) {
            AppSetting::put("revenue_target_{$p}", (string) (int) $data[$p]);
        }

        AuditLog::record(
            action: 'TARGET_UPDATE',
            entityType: 'setting',
            entityId: null,
            description: sprintf(
                'Target pendapatan: harian %d→%d, mingguan %d→%d, bulanan %d→%d',
                $before['daily'], $data['daily'], $before['weekly'], $data['weekly'], $before['monthly'], $data['monthly']
            ),
            actorType: 'operator',
            userId: $request->user()->user_id
        );

        return ApiResponse::success($this->current(), 'Target pendapatan disimpan.');
    }

    /** @return array{daily:int, weekly:int, monthly:int} */
    private function current(): array
    {
        $out = [];
        foreach (self::PERIODS as $p) {
            $out[$p] = (int) AppSetting::get("revenue_target_{$p}", (string) config("operator.revenue_targets.{$p}", 0));
        }

        return $out;
    }
}
