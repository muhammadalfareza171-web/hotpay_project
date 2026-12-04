<?php

namespace App\Console\Commands;

use App\Models\MachineProcess;
use App\Services\Hardware\ProcessProgressService;
use Illuminate\Console\Command;

/** Menyelesaikan proses mesin yang tertahan walau tidak ada yang membuka aplikasi. */
class AdvanceMachineProcesses extends Command
{
    protected $signature = 'hotpay:advance-processes';

    protected $description = 'Majukan proses mesin yang tertahan (hanya bila mesin fisik tidak terhubung dan auto_progress aktif)';

    public function handle(ProcessProgressService $progress): int
    {
        if (! $progress->enabled()) {
            $this->info('hardware.auto_progress nonaktif; tidak ada yang dilakukan.');

            return self::SUCCESS;
        }

        $moved = 0;
        MachineProcess::with('machine')
            ->whereIn('status', ['queued', 'heating', 'dispensing', 'ready_for_pickup'])
            ->orderBy('process_id')
            ->each(function (MachineProcess $process) use ($progress, &$moved) {
                $before = $process->status;
                if ($progress->advance($process)->status !== $before) {
                    $moved++;
                }
            });

        $this->info("Proses dimajukan: {$moved}");

        return self::SUCCESS;
    }
}
