<?php

namespace App\Services\Hardware;

use App\Models\AuditLog;
use App\Models\Machine;
use App\Models\MachineProcess;
use App\Models\Transaction;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class HardwareTriggerService
{
    protected ?string $triggerUrl;
    protected string $apiKey;
    protected int $defaultHeatingSec;
    protected int $defaultDispenseSec;

    public function __construct()
    {
        $this->triggerUrl = config('hardware.trigger_url');
        $this->apiKey = (string) config('hardware.api_key', '');
        $this->defaultHeatingSec = (int) config('hardware.default_heating_duration_sec', 60);
        $this->defaultDispenseSec = (int) config('hardware.default_dispense_duration_sec', 15);
    }

    /**
     * Send hardware trigger signal to vending machine controller
     */
    public function triggerHeatingAndDispense(Transaction $transaction): MachineProcess
    {
        $machine = $transaction->machine ?? Machine::find($transaction->machine_id);

        // Find or create the machine process record
        $process = MachineProcess::where('transaction_id', $transaction->transaction_id)->first();
        if (!$process) {
            $process = new MachineProcess();
            $process->transaction_id = $transaction->transaction_id;
            $process->machine_id = $transaction->machine_id;
            $process->queued_at = now();
        }

        $process->status = 'heating';
        $process->heating_started_at = now();
        $process->error_message = null;
        $process->save();

        // Update transaction status to processing
        $transaction->update(['status' => 'processing']);

        // Format items payload for hardware controller (ESP32/PLC)
        $itemsPayload = [];
        $transaction->loadMissing('items.product', 'items.slot');
        foreach ($transaction->items as $item) {
            $itemsPayload[] = [
                'item_id' => $item->item_id,
                'slot_code' => $item->slot?->slot_code ?? 'A1',
                'product_name' => $item->product?->product_name ?? 'Makanan Panas',
                'quantity' => $item->quantity,
                'heating_duration_sec' => $this->defaultHeatingSec,
            ];
        }

        $triggerPayload = [
            'command' => 'START_HEATING_AND_DISPENSE',
            'process_id' => $process->process_id,
            'transaction_id' => $transaction->transaction_id,
            'order_code' => $transaction->order_code,
            'machine_id' => $machine?->machine_id,
            'machine_code' => $machine?->machine_code,
            'items' => $itemsPayload,
            'timestamp' => now()->toIso8601String(),
        ];

        // Send HTTP trigger to hardware controller if URL is configured
        if (!empty($this->triggerUrl)) {
            try {
                $response = Http::withHeaders([
                    'X-Hardware-Key' => $this->apiKey,
                    'Content-Type' => 'application/json',
                ])->timeout(5)->post($this->triggerUrl, $triggerPayload);

                Log::info("Hardware trigger sent to {$this->triggerUrl}: Status " . $response->status());
            } catch (\Throwable $e) {
                Log::warning("Hardware trigger HTTP request failed ({$this->triggerUrl}): " . $e->getMessage());
                // The process remains 'heating' and can also be pulled via Hardware Polling API
            }
        }

        // Record Audit Log
        AuditLog::record(
            action: 'HARDWARE_TRIGGER_SENT',
            entityType: 'machine_process',
            entityId: $process->process_id,
            description: "Trigger pemanasan dikirim ke mesin {$machine?->machine_code} untuk order {$transaction->order_code}",
            actorType: 'system'
        );

        return $process;
    }

    /**
     * Update process state reported by hardware or simulated in development
     * Valid states: 'queued', 'heating', 'dispensing', 'ready_for_pickup', 'completed', 'failed'
     */
    public function updateProcessStatus(int $processId, string $status, ?string $errorMessage = null): MachineProcess
    {
        $process = MachineProcess::findOrFail($processId);

        // Proses yang sudah selesai/gagal tidak boleh dihidupkan lagi oleh laporan perangkat yang telat.
        if (in_array($process->status, ['completed', 'failed'], true)) {
            return $process;
        }

        $process->status = $status;
        $process->updated_at = now();

        if (in_array($status, ['dispensing', 'ready_for_pickup'], true) && empty($process->dispensed_at)) {
            $process->dispensed_at = now();
        } elseif ($status === 'completed') {
            if (empty($process->dispensed_at)) {
                $process->dispensed_at = now();
            }
            $process->completed_at = now();
            // Also mark transaction completed
            $process->transaction?->update(['status' => 'completed']);
        } elseif ($status === 'failed') {
            $process->error_message = $errorMessage ?? 'Hardware execution failure';
            $process->transaction?->update(['status' => 'failed']);
        }

        $process->save();

        AuditLog::record(
            action: 'HARDWARE_STATUS_UPDATE',
            entityType: 'machine_process',
            entityId: $process->process_id,
            description: "Status proses mesin berubah menjadi '{$status}'" . ($errorMessage ? ": {$errorMessage}" : ''),
            actorType: 'system'
        );

        return $process;
    }
}
