<?php

namespace Tests\Feature;

use App\Models\Machine;
use App\Models\MachineProcess;
use App\Models\Transaction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/** Proses mesin tidak boleh tertahan selamanya saat mesin fisik tidak terhubung. */
class ProcessProgressTest extends TestCase
{
    use RefreshDatabase;

    private function makeProcess(User $user, int $startedSecondsAgo, ?\DateTimeInterface $lastSeen = null): array
    {
        $machine = Machine::create([
            'machine_code' => 'T-' . uniqid(),
            'machine_name' => 'Uji',
            'location' => 'Lab',
            'status' => $lastSeen ? 'online' : 'offline',
            'last_seen_at' => $lastSeen,
            'created_at' => now(),
        ]);
        $trx = Transaction::create([
            'order_code' => 'TRX-TEST-' . strtoupper(substr(uniqid(), -6)),
            'machine_id' => $machine->machine_id,
            'user_id' => $user->user_id,
            'total_amount' => 10000,
            'status' => 'processing',
            'paid_at' => now()->subSeconds($startedSecondsAgo),
            'created_at' => now()->subSeconds($startedSecondsAgo),
            'updated_at' => now(),
        ]);
        $process = MachineProcess::create([
            'transaction_id' => $trx->transaction_id,
            'machine_id' => $machine->machine_id,
            'status' => 'heating',
            'queued_at' => now()->subSeconds($startedSecondsAgo),
            'heating_started_at' => now()->subSeconds($startedSecondsAgo),
        ]);

        return [$trx, $process];
    }

    public function test_heating_still_in_progress_before_duration(): void
    {
        config(['hardware.auto_progress' => true, 'hardware.default_heating_duration_sec' => 60]);
        $user = User::factory()->create();
        [$trx] = $this->makeProcess($user, 20);

        $this->actingAs($user, 'sanctum')
            ->getJson("/api/transactions/{$trx->order_code}/process-status")
            ->assertOk()
            ->assertJsonPath('data.process.status', 'heating');
    }

    public function test_ready_for_pickup_after_heating_duration_when_machine_offline(): void
    {
        config(['hardware.auto_progress' => true, 'hardware.default_heating_duration_sec' => 60, 'hardware.pickup_grace_sec' => 30]);
        $user = User::factory()->create();
        [$trx] = $this->makeProcess($user, 70);

        $this->actingAs($user, 'sanctum')
            ->getJson("/api/transactions/{$trx->order_code}/process-status")
            ->assertOk()
            ->assertJsonPath('data.process.status', 'ready_for_pickup');
    }

    public function test_completed_after_pickup_grace(): void
    {
        config(['hardware.auto_progress' => true, 'hardware.default_heating_duration_sec' => 60, 'hardware.pickup_grace_sec' => 30]);
        $user = User::factory()->create();
        [$trx] = $this->makeProcess($user, 200);

        $this->actingAs($user, 'sanctum')
            ->getJson("/api/transactions/{$trx->order_code}/process-status")
            ->assertOk()
            ->assertJsonPath('data.transaction_status', 'completed')
            ->assertJsonPath('data.process.status', 'completed');
    }

    public function test_live_machine_is_left_to_the_hardware(): void
    {
        config(['hardware.auto_progress' => true, 'hardware.default_heating_duration_sec' => 60]);
        $user = User::factory()->create();
        [$trx] = $this->makeProcess($user, 500, now());

        $this->actingAs($user, 'sanctum')
            ->getJson("/api/transactions/{$trx->order_code}/process-status")
            ->assertOk()
            ->assertJsonPath('data.process.status', 'heating');
    }

    public function test_auto_progress_can_be_disabled(): void
    {
        config(['hardware.auto_progress' => false, 'hardware.default_heating_duration_sec' => 60]);
        $user = User::factory()->create();
        [$trx] = $this->makeProcess($user, 500);

        $this->actingAs($user, 'sanctum')
            ->getJson("/api/transactions/{$trx->order_code}/process-status")
            ->assertOk()
            ->assertJsonPath('data.process.status', 'heating');
    }

    public function test_operator_can_force_ready_and_customer_cannot_use_operator_route(): void
    {
        config(['hardware.auto_progress' => false]);
        $customer = User::factory()->create();
        $operator = User::factory()->operator()->create();
        [$trx] = $this->makeProcess($customer, 10);

        $this->actingAs($customer, 'sanctum')
            ->postJson("/api/operator/orders/{$trx->order_code}/process", ['action' => 'ready'])
            ->assertStatus(403);

        $this->actingAs($operator, 'sanctum')
            ->postJson("/api/operator/orders/{$trx->order_code}/process", ['action' => 'ready'])
            ->assertOk()
            ->assertJsonPath('data.process.status', 'ready_for_pickup');

        $this->actingAs($operator, 'sanctum')
            ->getJson('/api/operator/orders')
            ->assertOk()
            ->assertJsonPath('data.meta.total', 1);
    }

    public function test_customer_can_cancel_pending_order_only(): void
    {
        $user = User::factory()->create();
        [$trx] = $this->makeProcess($user, 10);

        // Sudah diproses -> tidak bisa dibatalkan.
        $this->actingAs($user, 'sanctum')
            ->postJson("/api/transactions/{$trx->order_code}/cancel")
            ->assertStatus(409);

        $trx->update(['status' => 'pending']);
        $this->actingAs($user, 'sanctum')
            ->postJson("/api/transactions/{$trx->order_code}/cancel")
            ->assertOk();

        $this->assertSame('cancelled', $trx->fresh()->status);
    }

    public function test_acknowledge_closes_order_so_it_is_no_longer_active(): void
    {
        config(['hardware.auto_progress' => false]);
        $user = User::factory()->create();
        [$trx, $process] = $this->makeProcess($user, 100);
        $process->update(['status' => 'ready_for_pickup', 'dispensed_at' => now()]);

        // Masih aktif sebelum pelanggan menekan SELESAI.
        $this->actingAs($user, 'sanctum')->getJson('/api/orders/active')
            ->assertOk()->assertJsonPath('data.orderCode', $trx->order_code);

        $this->actingAs($user, 'sanctum')
            ->postJson("/api/transactions/{$trx->order_code}/acknowledge")
            ->assertOk();

        $this->assertSame('completed', $trx->fresh()->status);
        $this->actingAs($user, 'sanctum')->getJson('/api/orders/active')
            ->assertOk()->assertJsonPath('data', null);
    }

    public function test_acknowledge_rejected_while_still_cooking(): void
    {
        config(['hardware.auto_progress' => false]);
        $user = User::factory()->create();
        [$trx] = $this->makeProcess($user, 10);

        $this->actingAs($user, 'sanctum')
            ->postJson("/api/transactions/{$trx->order_code}/acknowledge")
            ->assertStatus(409);
    }

    public function test_simulator_finishes_orders_of_its_machine(): void
    {
        config(['hardware.auto_progress' => true, 'hardware.default_heating_duration_sec' => 60, 'hardware.pickup_grace_sec' => 30]);
        $user = User::factory()->create();
        [, $process] = $this->makeProcess($user, 70);

        $this->artisan('hotpay:simulate-machine', ['code' => $process->machine->machine_code, '--once' => true])
            ->assertExitCode(0);

        $this->assertSame('ready_for_pickup', $process->fresh()->status);
    }
}
