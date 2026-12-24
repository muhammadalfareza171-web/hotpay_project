<?php

namespace Tests\Unit;

use App\Models\MachineProcess;
use App\Services\Hardware\ProcessProgressService;
use Illuminate\Support\Carbon;
use Tests\TestCase;

/**
 * Unit Test #4 - ProcessProgressService (percabangan status proses mesin berdasarkan waktu).
 * Tanpa database: model hanya dibuat di memori.
 * Jalankan: php artisan test --filter=ProcessProgressLogicTest
 */
class ProcessProgressLogicTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();

        Carbon::setTestNow('2026-12-22 10:00:00');
        config([
            'hardware.default_heating_duration_sec' => 60,
            'hardware.pickup_grace_sec' => 30,
        ]);
    }

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    private function processStartedSecondsAgo(int $seconds): MachineProcess
    {
        return new MachineProcess([
            'status' => 'heating',
            'heating_started_at' => now()->subSeconds($seconds),
        ]);
    }

    public function test_target_status_masih_heating_di_awal_proses(): void
    {
        $service = app(ProcessProgressService::class);

        $this->assertEquals('heating', $service->targetStatus($this->processStartedSecondsAgo(5)));
    }

    public function test_target_status_dispensing_pada_10_detik_terakhir_pemanasan(): void
    {
        $service = app(ProcessProgressService::class);

        $this->assertEquals('dispensing', $service->targetStatus($this->processStartedSecondsAgo(50)));
    }

    public function test_target_status_ready_for_pickup_setelah_pemanasan_selesai(): void
    {
        $service = app(ProcessProgressService::class);

        $this->assertEquals('ready_for_pickup', $service->targetStatus($this->processStartedSecondsAgo(60)));
    }

    public function test_target_status_completed_setelah_masa_tenggang_pengambilan(): void
    {
        $service = app(ProcessProgressService::class);

        $this->assertEquals('completed', $service->targetStatus($this->processStartedSecondsAgo(90)));
    }

    public function test_describe_menghitung_persentase_heating_dari_waktu_berjalan(): void
    {
        $info = ProcessProgressService::describe($this->processStartedSecondsAgo(30));

        $this->assertEquals('Sedang Disiapkan / Dipanaskan', $info['stage_label']);
        $this->assertEquals(40, $info['progress_percent']); // 30/60 x 80
    }

    public function test_describe_status_tetap_dan_status_gagal(): void
    {
        $queued = ProcessProgressService::describe(new MachineProcess(['status' => 'queued']));
        $ready = ProcessProgressService::describe(new MachineProcess(['status' => 'ready_for_pickup']));
        $failed = ProcessProgressService::describe(new MachineProcess(['status' => 'failed']));

        $this->assertEquals(5, $queued['progress_percent']);
        $this->assertEquals(100, $ready['progress_percent']);
        $this->assertEquals(0, $failed['progress_percent']);
        $this->assertEquals('Gagal Diproses Mesin', $failed['stage_label']);
    }
}
