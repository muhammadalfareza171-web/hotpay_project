<?php

namespace App\Services\Hardware;

use App\Models\MachineProcess;
use Illuminate\Support\Facades\Cache;

/**
 * Memajukan status proses mesin berdasarkan waktu BILA mesin fisik tidak terhubung.
 *
 * Masalah yang diselesaikan: status proses hanya berubah ketika perangkat vending melapor lewat
 * /api/device/process/{id}/status. Tanpa perangkat (uji coba / mesin mati) status tertahan di
 * "heating" dan aplikasi pelanggan macet di 95%.
 *
 * Aturan:
 *  - Hanya aktif bila config hardware.auto_progress = true.
 *  - Mesin yang mengirim heartbeat dalam `alive_window_seconds` TIDAK disentuh (mesin yang menentukan).
 *  - Status hanya bergerak maju: queued -> heating -> ready_for_pickup -> completed.
 */
class ProcessProgressService
{
    private const ORDER = [
        'queued' => 0,
        'heating' => 1,
        'dispensing' => 2,
        'ready_for_pickup' => 3,
        'completed' => 4,
    ];

    public function __construct(protected HardwareTriggerService $hardware)
    {
    }

    public function enabled(): bool
    {
        return (bool) config('hardware.auto_progress', false);
    }

    public function machineIsLive(MachineProcess $process): bool
    {
        return $process->machine?->isLive() ?? false;
    }

    /** Status yang seharusnya sudah tercapai menurut waktu. */
    public function targetStatus(MachineProcess $process): string
    {
        $started = $process->heating_started_at ?? $process->queued_at ?? now();
        $elapsed = (int) $started->diffInSeconds(now(), true);

        $heating = max(1, (int) config('hardware.default_heating_duration_sec', 60));
        $dispenseWindow = $heating >= 6 ? min(10, intdiv($heating, 3)) : 0;
        $grace = max(0, (int) config('hardware.pickup_grace_sec', 30));

        if ($elapsed >= $heating + $grace) {
            return 'completed';
        }
        if ($elapsed >= $heating) {
            return 'ready_for_pickup';
        }
        if ($dispenseWindow > 0 && $elapsed >= ($heating - $dispenseWindow)) {
            return 'dispensing';
        }

        return 'heating';
    }

    /** Ringkasan tahap & persentase untuk tampilan progres real-time (KF03). */
    public static function describe(MachineProcess $process): array
    {
        $label = match ($process->status) {
            'queued' => 'Dalam Antrian Mesin',
            'heating' => 'Sedang Disiapkan / Dipanaskan',
            'dispensing' => 'Sedang Dikeluarkan ke Baki Pengambilan',
            'ready_for_pickup' => 'Siap Diambil di Baki Mesin',
            'completed' => 'Pesanan Selesai',
            'failed' => 'Gagal Diproses Mesin',
            default => ucfirst((string) $process->status),
        };

        $percent = match ($process->status) {
            'queued' => 5,
            'heating' => 50,
            'dispensing' => 85,
            'ready_for_pickup', 'completed' => 100,
            default => 0,
        };

        if ($process->status === 'heating') {
            $started = $process->heating_started_at ?? $process->queued_at;
            $heating = max(1, (int) config('hardware.default_heating_duration_sec', 60));
            if ($started) {
                $elapsed = (int) $started->diffInSeconds(now(), true);
                $percent = max(10, min(80, (int) round(($elapsed / $heating) * 80)));
            }
        }

        return [
            'stage_label' => $label,
            'progress_percent' => $percent,
        ];
    }

    /** Majukan proses bila perlu; selalu mengembalikan proses terbaru. */
    public function advance(MachineProcess $process, bool $fromSimulator = false): MachineProcess
    {
        if (! $this->enabled() || ! array_key_exists($process->status, self::ORDER) || $process->status === 'completed') {
            return $process;
        }
        // Simulator berperan sebagai mesin itu sendiri, jadi ia boleh memajukan prosesnya.
        if (! $fromSimulator && $this->machineIsLive($process)) {
            return $process;
        }

        $target = $this->targetStatus($process);
        if (self::ORDER[$target] <= self::ORDER[$process->status]) {
            return $process;
        }

        // Kunci agar polling bersamaan tidak mencatat perubahan yang sama dua kali.
        $lock = Cache::lock('process-advance:' . $process->process_id, 5);
        if (! $lock->get()) {
            return $process->fresh() ?? $process;
        }

        try {
            $current = $process->fresh();
            if ($current && array_key_exists($current->status, self::ORDER)
                && self::ORDER[$target] > self::ORDER[$current->status]) {
                return $this->hardware->updateProcessStatus($current->process_id, $target);
            }

            return $current ?? $process;
        } finally {
            $lock->release();
        }
    }
}
