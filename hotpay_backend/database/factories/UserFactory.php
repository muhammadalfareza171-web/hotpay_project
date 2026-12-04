<?php

namespace Database\Factories;

use App\Models\User;
use Illuminate\Database\Eloquent\Factories\Factory;
use Illuminate\Support\Facades\Hash;

/**
 * @extends Factory<User>
 */
class UserFactory extends Factory
{
    protected $model = User::class;

    protected static ?string $password;

    public function definition(): array
    {
        return [
            'full_name' => fake()->name(),
            'email' => fake()->unique()->safeEmail(),
            'phone' => '628' . fake()->unique()->numerify('##########'),
            'password_hash' => static::$password ??= Hash::make('password123'),
            'role' => 'customer',
            'is_active' => true,
            'is_verified' => true,
        ];
    }

    public function unverified(): static
    {
        return $this->state(fn () => ['is_verified' => false]);
    }

    public function operator(): static
    {
        return $this->state(fn () => ['role' => 'operator']);
    }
}
