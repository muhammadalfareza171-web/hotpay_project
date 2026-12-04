<?php

namespace App\Console\Commands;

use App\Models\AuditLog;
use App\Models\Machine;
use Illuminate\Console\Command;

/** Menyelaraskan kolom `machines.status` dengan kenyataan: mesin yang diam > jendela waktu menjadi offline. */
class SyncMachineStatus extends Command
{
    protected $signature = 'hotpay:sync-machine-status';

    protected $description = 'Tandai mesin offline bila tidak ada sinyal dalam jendela waktu (hardware.alive_window_seconds)';

    public function handle(): int
    {
        $changed = 0;
        Machine::query()->each(function (Machine $m) use (&$changed) {
            $target = $m->isLive() ? 'online' : 'offline';
            if ($m->status !== $target) {
                $m->update(['status' => $target]);
                AuditLog::record(
                    action: $target === 'online' ? 'MACHINE_ONLINE' : 'MACHINE_OFFLINE',
                    entityType: 'machine',
                    entityId: $m->machine_id,
                    description: "Mesin {$m->machine_code} " . ($target === 'online' ? 'terhubung kembali' : 'tidak mengirim sinyal, ditandai offline'),
                    actorType: 'system'
                );
                $changed++;
            }
        });
        $this->info("Status mesin diperbarui: {$changed}");

        return self::SUCCESS;
    }
}
