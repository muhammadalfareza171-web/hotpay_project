<?php

namespace Tests\Feature;

use App\Models\Machine;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class MachineStatusTest extends TestCase
{
    use RefreshDatabase;

    private function machine(?\DateTimeInterface $lastSeen = null): Machine
    {
        return Machine::create([
            'machine_code' => 'HP-TEST',
            'machine_name' => 'Uji',
            'location' => 'Lab',
            'status' => 'offline',
            'last_seen_at' => $lastSeen,
            'created_at' => now(),
        ]);
    }

    public function test_recent_heartbeat_means_live_online(): void
    {
        config(['hardware.simulate_online' => false, 'hardware.alive_window_seconds' => 120]);
        $this->machine(now()->subSeconds(30));

        $this->getJson('/api/machines/primary')->assertOk()
            ->assertJsonPath('data.is_online', true)
            ->assertJsonPath('data.is_simulated', false);
    }

    public function test_old_heartbeat_means_offline(): void
    {
        config(['hardware.simulate_online' => false, 'hardware.alive_window_seconds' => 120]);
        $this->machine(now()->subSeconds(500));

        $this->getJson('/api/machines/primary')->assertOk()
            ->assertJsonPath('data.is_online', false)
            ->assertJsonPath('data.status', 'OFFLINE');
    }

    public function test_never_seen_machine_is_offline(): void
    {
        config(['hardware.simulate_online' => false]);
        $this->machine(null);

        $this->getJson('/api/machines/primary')->assertOk()
            ->assertJsonPath('data.is_online', false);
    }

    public function test_simulation_mode_reports_online_but_flags_it(): void
    {
        config(['hardware.simulate_online' => true]);
        $this->machine(null);

        $this->getJson('/api/machines/primary')->assertOk()
            ->assertJsonPath('data.is_online', true)
            ->assertJsonPath('data.is_simulated', true);
    }

    public function test_device_heartbeat_makes_machine_live(): void
    {
        config(['hardware.simulate_online' => false, 'hardware.api_key' => 'kunci-uji']);
        $this->machine(null);

        $this->postJson('/api/device/heartbeat/HP-TEST', ['temperature_c' => 85, 'network_ms' => 40], ['X-Hardware-Key' => 'kunci-uji'])
            ->assertOk();

        $this->getJson('/api/machines/primary')->assertOk()
            ->assertJsonPath('data.is_online', true)
            ->assertJsonPath('data.is_simulated', false);
    }

    public function test_sync_command_marks_silent_machine_offline(): void
    {
        config(['hardware.alive_window_seconds' => 120]);
        $m = $this->machine(now()->subSeconds(900));
        $m->update(['status' => 'online']);

        $this->artisan('hotpay:sync-machine-status')->assertSuccessful();

        $this->assertSame('offline', $m->fresh()->status);
    }
}
