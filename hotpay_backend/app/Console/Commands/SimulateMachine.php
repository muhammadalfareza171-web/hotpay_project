<?php

namespace App\Console\Commands;

use App\Models\Machine;
use App\Models\MachineProcess;
use App\Services\Hardware\ProcessProgressService;
use Illuminate\Console\Command;

/**
 * Simulator mesin untuk demo / pengembangan (bukan production).
 * Mengirim "heartbeat" berkala persis seperti mesin asli (Machine::markSeen) lengkap dengan
 * suhu & ping yang bervariasi, sehingga dashboard operator tampil hidup:
 * "Terakhir diperbarui: Baru saja", suhu bergerak, jaringan berubah.
 *
 *   php artisan hotpay:simulate-machine                 mesin pertama, kirim tiap 5 detik (Ctrl+C untuk berhenti)
 *   php artisan hotpay:simulate-machine HP-BTM-001      mesin tertentu
 *   php artisan hotpay:simulate-machine --interval=10   kirim tiap 10 detik
 *   php artisan hotpay:simulate-machine --once          kirim satu kali lalu selesai
 *
 * Catatan: interval harus lebih kecil dari HARDWARE_ALIVE_WINDOW_SEC (bawaan 120 detik)
 * agar mesin dianggap online.
 */
class SimulateMachine extends Command
{
    protected $signature = 'hotpay:simulate-machine
                            {code? : machine_code (bawaan: mesin pertama)}
                            {--interval=5 : Jeda antar heartbeat (detik)}
                            {--once : Kirim satu heartbeat saja}';

    protected $description = 'Simulasikan heartbeat mesin (suhu & ping bervariasi) untuk demo. Nonaktif di production';

    public function handle(ProcessProgressService $progress): int
    {
        if (app()->isProduction()) {
            $this->error('Simulator dinonaktifkan di production. Mesin asli harus mengirim heartbeat sendiri.');

            return self::FAILURE;
        }

        $code = $this->argument('code');
        $machine = $code
            ? Machine::where('machine_code', $code)->first()
            : Machine::orderBy('machine_id')->first();

        if (! $machine) {
            $this->error($code ? "Mesin dengan kode {$code} tidak ditemukan." : 'Belum ada mesin di database (jalankan seeder dulu).');

            return self::FAILURE;
        }

        $interval = max(1, (int) $this->option('interval'));
        $window = (int) config('hardware.alive_window_seconds', 120);
        if ($interval >= $window) {
            $this->warn("Interval {$interval}s >= jendela online {$window}s: mesin bisa terlihat offline di sela heartbeat.");
        }

        $temp = random_int(83, 87);
        $this->info("Simulator mesin {$machine->machine_code} aktif (tiap {$interval} detik). Tekan Ctrl+C untuk berhenti.");

        do {
            // suhu bergerak pelan di sekitar 80-90°C, ping acak 20-120 ms
            $temp = max(80, min(90, $temp + random_int(-1, 1)));
            $ms = random_int(20, 120);

            $machine->markSeen(['temperature_c' => $temp, 'network_ms' => $ms]);
            $this->line('[' . now()->format('H:i:s') . "] heartbeat  suhu={$temp}°C  ping={$ms}ms");

            // Kerjakan juga pesanannya, bukan hanya heartbeat; tanpa ini progres macet di 95%.
            MachineProcess::where('machine_id', $machine->machine_id)
                ->whereIn('status', ['queued', 'heating', 'dispensing', 'ready_for_pickup'])
                ->get()
                ->each(fn (MachineProcess $p) => $progress->advance($p, true));

            if ($this->option('once')) {
                break;
            }
            sleep($interval);
        } while (true);

        return self::SUCCESS;
    }
}
