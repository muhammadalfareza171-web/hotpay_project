<?php

namespace App\Http\Controllers\Api\Device;

use App\Http\Controllers\Controller;
use App\Models\AuditLog;
use App\Models\Machine;
use App\Models\MachineProcess;
use App\Models\MachineSlot;
use App\Services\Hardware\HardwareTriggerService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class DeviceController extends Controller
{
    protected HardwareTriggerService $hardwareService;

    public function __construct(HardwareTriggerService $hardwareService)
    {
        $this->hardwareService = $hardwareService;
    }

    /**
     * Machine Heartbeat ping
     */
    public function heartbeat(Request $request, string $machineCode): JsonResponse
    {
        $machine = Machine::where('machine_code', $machineCode)->first();
        if (!$machine) {
            return ApiResponse::error("Mesin dengan kode {$machineCode} tidak ditemukan.", 404);
        }

        // Telemetri opsional dari mesin: {"temperature_c": 85, "network_ms": 99}
        $telemetry = $request->validate([
            'temperature_c' => 'nullable|integer|between:-50,500',
            'network_ms' => 'nullable|integer|min:0|max:600000',
        ]);

        $machine->markSeen(array_filter($telemetry, fn ($v) => $v !== null));

        return ApiResponse::success([
            'machine_id' => $machine->machine_id,
            'machine_code' => $machine->machine_code,
            'status' => $machine->status,
            'last_seen_at' => $machine->last_seen_at,
            'temperature_c' => $machine->temperature_c,
            'network_ms' => $machine->network_ms,
        ], 'Heartbeat berhasil dicatat.');
    }

    /**
     * Polling endpoint for Vending Machine controller (ESP32 / Arduino / PLC)
     */
    public function getPendingCommand(Request $request, string $machineCode): JsonResponse
    {
        $machine = Machine::where('machine_code', $machineCode)->first();
        if (!$machine) {
            return ApiResponse::error("Mesin dengan kode {$machineCode} tidak ditemukan.", 404);
        }

        $machine->markSeen(); // polling perintah = tanda mesin hidup

        $process = MachineProcess::with(['transaction.items.slot', 'transaction.items.product'])
            ->where('machine_id', $machine->machine_id)
            ->whereIn('status', ['queued', 'heating'])
            ->oldest('queued_at')
            ->first();

        if (!$process) {
            return ApiResponse::success(null, 'Tidak ada antrian pemanasan makanan.');
        }

        $items = [];
        if ($process->transaction) {
            foreach ($process->transaction->items as $item) {
                $items[] = [
                    'slot_code' => $item->slot?->slot_code ?? 'A1',
                    'product_name' => $item->product?->product_name ?? 'Makanan Panas',
                    'quantity' => $item->quantity,
                    'heating_duration_sec' => 60,
                    'target_temp' => $item->slot?->temperature ?? 85,
                ];
            }
        }

        return ApiResponse::success([
            'process_id' => $process->process_id,
            'order_code' => $process->transaction?->order_code,
            'status' => $process->status,
            'items' => $items,
            'queued_at' => $process->queued_at,
        ], 'Perintah pemanasan aktif ditemukan.');
    }

    /**
     * Vending hardware reports progress back to backend
     * Valid statuses: heating, dispensing, ready_for_pickup, completed, failed
     */
    public function updateProcessStatus(Request $request, int $processId): JsonResponse
    {
        $request->validate([
            'status' => 'required|string|in:heating,dispensing,ready_for_pickup,completed,failed',
            'error_message' => 'nullable|string',
        ]);

        $process = $this->hardwareService->updateProcessStatus(
            $processId,
            $request->status,
            $request->error_message
        );
        $process->machine?->markSeen(); // laporan status = tanda mesin hidup

        return ApiResponse::success([
            'process_id' => $process->process_id,
            'status' => $process->status,
            'transaction_id' => $process->transaction_id,
            'updated_at' => $process->updated_at,
        ], "Status perangkat keras berhasil diperbarui menjadi {$process->status}.");
    }

    /**
     * Get machine slot status for physical machine
     */
    public function getSlots(Request $request, string $machineCode): JsonResponse
    {
        $machine = Machine::where('machine_code', $machineCode)->first();
        if (!$machine) {
            return ApiResponse::error('Mesin tidak ditemukan.', 404);
        }

        $slots = MachineSlot::with('product')
            ->where('machine_id', $machine->machine_id)
            ->get();

        return ApiResponse::success($slots);
    }
}
