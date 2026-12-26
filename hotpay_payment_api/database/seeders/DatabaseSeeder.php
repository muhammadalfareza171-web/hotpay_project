<?php

namespace Database\Seeders;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;

/**
 * Seeder minimal untuk pengujian mandiri HotPay Payment API
 * (jika tidak menggunakan database hotpay_backend yang sudah terisi).
 */
class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        $machine = Machine::firstOrCreate(
            ['machine_code' => 'HP-001'],
            [
                'machine_name' => 'HotPay Kios Utama',
                'location' => 'Lobby Utama',
                'status' => 'online',
                'created_at' => now(),
            ]
        );

        $product = Product::firstOrCreate(
            ['product_name' => 'Mie Sagu Spesial'],
            [
                'category' => 'Makanan Berat',
                'price' => 18000,
                'is_active' => true,
            ]
        );

        MachineSlot::firstOrCreate(
            ['machine_id' => $machine->machine_id, 'slot_code' => 'A1'],
            [
                'product_id' => $product->product_id,
                'stock_qty' => 10,
                'max_capacity' => 12,
                'low_stock_threshold' => 3,
                'temperature' => 85,
                'is_active' => true,
            ]
        );

        User::firstOrCreate(
            ['email' => 'customer@hotpay.test'],
            [
                'full_name' => 'Pelanggan Demo',
                'phone' => '6281200001111',
                'password_hash' => Hash::make('password123'),
                'role' => User::ROLE_CUSTOMER,
                'is_active' => true,
                'is_verified' => true,
            ]
        );

        User::firstOrCreate(
            ['email' => 'operator@hotpay.test'],
            [
                'full_name' => 'Operator Demo',
                'phone' => '6281200009999',
                'password_hash' => Hash::make('password123'),
                'role' => User::ROLE_OPERATOR,
                'is_active' => true,
                'is_verified' => true,
            ]
        );
    }
}
