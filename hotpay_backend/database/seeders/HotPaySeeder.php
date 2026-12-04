<?php

namespace Database\Seeders;

use App\Models\Machine;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;

/**
 * Data awal HotPay (katalog menu, mesin, slot, akun operator).
 * Idempoten: hanya MENAMBAH data yang belum ada, tidak pernah menimpa data yang sudah ada.
 */
class HotPaySeeder extends Seeder
{
    public function run(): void
    {
        $machine = Machine::firstOrCreate(
            ['machine_code' => 'HP-BTM-001'],
            [
                'machine_name' => 'Kios VM-01',
                'location' => 'PT. Jaya Abadi, Mukakuning, Batam',
                'status' => 'offline', // berubah menjadi online saat mesin mengirim heartbeat
                'created_at' => now(),
            ]
        );

        $heavy = ['category' => 'Makanan Berat', 'sub_category' => 'Makanan Berat • Siap Saji Otomatis', 'portion_size' => '1 Mangkok (350g)'];
        $snack = ['category' => 'Camilan', 'sub_category' => 'Camilan • Box Isi 4 Pcs', 'portion_size' => '1 Box Isi 4 Pcs (240g)'];

        $menu = [
            ['A1', 'Mie Tarempa Seafood', 28000, 'menu/mie-tarempa-seafood.jpg', 'Mie kuning pipih bertekstur kenyal dengan topping seafood',
                'Mie pipih kenyal khas Kepulauan Riau yang ditumis rempah cabe pedas manis gurih, dengan topping seafood segar pilihan, telur orak-arik, dan taburan bawang goreng renyah aromatik.', $heavy],
            ['A2', 'Mie Tarempa Ayam', 25000, 'menu/mie-tarempa-ayam.jpg', 'Mie kuning pipih bertekstur kenyal dengan topping ayam',
                'Mie kuning pipih kenyal khas Kepulauan Riau berpadu dengan bumbu rempah aromatik pedas gurih, dilengkapi suwiran ayam lezat dan sayuran segar.', $heavy],
            ['A3', 'Mie Tarempa Ori', 20000, 'menu/mie-tarempa-ori.jpg', 'Mie kuning pipih bertekstur kenyal khas Kepulauan Riau',
                'Mie kuning pipih bertekstur kenyal khas Kepulauan Riau ditumis dengan bumbu original rempah khas Melayu.', $heavy],
            ['B1', 'Mie Sagu', 18000, 'menu/mie-sagu.jpg', 'Mie sagu kenyal khas dengan kaldu gurih dan bumbu rempah.',
                'Mie sagu kenyal khas Kepulauan Riau yang diolah dari pati sagu murni pilihan, disajikan dengan kaldu ayam kampung gurih berrempah aromatik, suwiran ayam empuk, telur rebus, dan taburan seledri serta bawang goreng renyah.', $heavy],
            ['B2', 'Luti Gendang Ikan', 16000, 'menu/luti-gendang-ikan.jpg', 'Roti dengan isian abon ikan berisi 4pcs',
                'Roti goreng khas Anambas dengan tekstur renyah di luar dan lembut di dalam, berisi abon ikan tongkol gurih berbumbu rempah pedas manis. Disajikan dalam box higienis isi 4 pcs.', $snack],
            ['B3', 'Luti Gendang Ayam', 10000, 'menu/luti-gendang-ayam.jpg', 'Roti dengan isian abon ayam berisi 4pcs',
                'Roti goreng khas Anambas dengan tekstur renyah di luar dan lembut di dalam, berisi abon ayam gurih berbumbu rempah pedas manis. Disajikan dalam box higienis isi 4 pcs.', $snack],
        ];

        foreach ($menu as [$slotCode, $name, $price, $image, $short, $long, $meta]) {
            $product = Product::firstOrCreate(
                ['product_name' => $name],
                $meta + [
                    'description' => $short,
                    'full_description' => $long,
                    'price' => $price,
                    'image_url' => $image,
                    'prep_time_sec' => 180,
                    'cook_time' => '< 3 Menit Otomatis',
                    'hygiene_spec' => 'Food Grade 100°C',
                    'notice_text' => 'Pesanan langsung disiapkan dan dipanaskan otomatis oleh modul dispenser kios setelah pembayaran.',
                    'rating' => 4.8,
                    'is_active' => true,
                ]
            );

            // Slot dibuat sekali; stok awal untuk uji coba, selanjutnya dikelola operator.
            MachineSlot::firstOrCreate(
                ['machine_id' => $machine->machine_id, 'slot_code' => $slotCode],
                [
                    'product_id' => $product->product_id,
                    'stock_qty' => 10,
                    'max_capacity' => 12,
                    'low_stock_threshold' => 3,
                    'temperature' => 85,
                    'is_active' => true,
                    'updated_at' => now(),
                ]
            );
        }

        $this->seedOperator();
    }

    /** Akun operator dibuat dari .env; tidak ada kata sandi bawaan yang tertanam di kode. */
    private function seedOperator(): void
    {
        $phone = preg_replace('/\D/', '', (string) env('OPERATOR_PHONE', ''));
        $password = (string) env('OPERATOR_PASSWORD', '');

        if ($phone === '' || $password === '') {
            $this->command?->warn('OPERATOR_PHONE / OPERATOR_PASSWORD belum diisi di .env, akun operator dilewati.');
            return;
        }

        if (str_starts_with($phone, '0')) {
            $phone = '62' . substr($phone, 1);
        } elseif (str_starts_with($phone, '8')) {
            $phone = '62' . $phone;
        }

        if (User::where('phone', $phone)->orWhere('phone', '0' . substr($phone, 2))->exists()) {
            $this->command?->info('Akun dengan nomor operator tersebut sudah ada, tidak diubah.');
            return;
        }

        User::create([
            'full_name' => env('OPERATOR_NAME', 'Operator HotPay'),
            'email' => env('OPERATOR_EMAIL', "operator{$phone}@hotpay.local"),
            'phone' => $phone,
            'password_hash' => Hash::make($password),
            'role' => 'operator',
            'is_active' => true,
            'is_verified' => true,
        ]);

        $this->command?->info("Akun operator dibuat untuk {$phone}.");
    }
}
