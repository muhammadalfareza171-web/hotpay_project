<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Memastikan sisi customer dan operator benar-benar terpisah:
 * token satu peran tidak bisa dipakai di rute peran lain.
 */
class RoleSeparationTest extends TestCase
{
    use RefreshDatabase;

    public function test_operator_token_is_rejected_on_customer_routes(): void
    {
        $operator = User::factory()->operator()->create();

        $this->actingAs($operator, 'sanctum')->getJson('/api/user/profile')->assertStatus(403);
        $this->actingAs($operator, 'sanctum')->getJson('/api/orders/history')->assertStatus(403);
        $this->actingAs($operator, 'sanctum')->getJson('/api/orders/active')->assertStatus(403);
        $this->actingAs($operator, 'sanctum')
            ->postJson('/api/transactions', ['items' => [['product_id' => 1, 'quantity' => 1]]])
            ->assertStatus(403);
        $this->actingAs($operator, 'sanctum')->postJson('/api/auth/logout')->assertStatus(403);
    }

    public function test_customer_token_is_rejected_on_operator_routes(): void
    {
        $customer = User::factory()->create();

        foreach (['alerts', 'slots', 'inventory', 'revenue', 'profile'] as $path) {
            $this->actingAs($customer, 'sanctum')->getJson("/api/operator/{$path}")->assertStatus(403);
        }
        $this->actingAs($customer, 'sanctum')->getJson('/api/dashboard/operator')->assertStatus(403);
        $this->actingAs($customer, 'sanctum')->postJson('/api/operator/logout')->assertStatus(403);
    }

    public function test_customer_and_operator_logins_do_not_cross_over(): void
    {
        User::factory()->create(['phone' => '6281200000001']);
        User::factory()->operator()->create(['phone' => '6281200000002']);

        // Operator tidak bisa masuk lewat pintu login pelanggan, dan sebaliknya.
        $this->postJson('/api/auth/login', ['phone' => '081200000002', 'password' => 'password123'])->assertStatus(401);
        $this->postJson('/api/operator/login', ['phone' => '081200000001', 'password' => 'password123'])->assertStatus(401);

        $this->postJson('/api/auth/login', ['phone' => '081200000001', 'password' => 'password123'])->assertOk();
        $this->postJson('/api/operator/login', ['phone' => '081200000002', 'password' => 'password123'])->assertOk();
    }

    public function test_shared_routes_are_open_to_everyone(): void
    {
        $this->getJson('/api/health')->assertOk();
        $this->getJson('/api/products')->assertOk();

        $this->actingAs(User::factory()->operator()->create(), 'sanctum')->getJson('/api/products')->assertOk();
        $this->actingAs(User::factory()->create(), 'sanctum')->getJson('/api/products')->assertOk();
    }
}
