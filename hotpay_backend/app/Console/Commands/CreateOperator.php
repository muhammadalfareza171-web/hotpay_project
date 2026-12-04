<?php

namespace App\Console\Commands;

use App\Models\User;
use App\Services\Operator\NotificationService;
use App\Services\Whatsapp\OperatorWhatsappNotifier;
use App\Support\PhoneNumber;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Hash;

/**
 * Developer mendaftarkan operator (tidak ada registrasi publik untuk operator).
 *
 *   php artisan operator:create 08123456789 --name="Budi Santoso"
 *   php artisan operator:create 08123456789 --name="Budi" --password="rahasia123"
 *   php artisan operator:create 08123456789 --reset-password     (ganti kata sandi operator yang sudah ada)
 *
 * Nomor yang didaftarkan di sini otomatis menjadi tujuan WhatsApp peringatan stok.
 */
class CreateOperator extends Command
{
    protected $signature = 'operator:create
        {phone : Nomor WhatsApp / HP operator (08xx / 628xx / +628xx)}
        {--name= : Nama lengkap operator}
        {--email= : Email (opsional, otomatis dibuat bila kosong)}
        {--password= : Kata sandi min. 8 karakter (kosongkan agar diminta lewat prompt tersembunyi)}
        {--reset-password : Ganti kata sandi bila operator dengan nomor ini sudah ada}
        {--no-wa : Jangan kirim WhatsApp sambutan / rekap stok}';

    protected $description = 'Daftarkan (atau perbarui) akun operator langsung ke database';

    public function handle(NotificationService $notifications, OperatorWhatsappNotifier $whatsapp): int
    {
        $phone = PhoneNumber::normalize((string) $this->argument('phone'));
        if (! preg_match('/^628\d{8,11}$/', $phone)) {
            $this->error('Nomor tidak valid. Contoh: 08123456789 atau 628123456789.');

            return self::FAILURE;
        }

        $existing = User::withPhone($phone)->first();

        if ($existing && $existing->role !== User::ROLE_OPERATOR) {
            $this->error("Nomor {$phone} sudah dipakai akun {$existing->role} (#{$existing->user_id}). "
                . 'Gunakan nomor lain agar akun pelanggan tidak berubah peran.');

            return self::FAILURE;
        }

        $wantsPassword = ! $existing || $this->option('reset-password') || $this->option('password');
        $password = null;

        if ($wantsPassword) {
            $password = (string) ($this->option('password') ?: $this->secret('Kata sandi operator (min. 8 karakter)'));
            if (mb_strlen($password) < 8) {
                $this->error('Kata sandi minimal 8 karakter.');

                return self::FAILURE;
            }
            if (! $this->option('password') && $password !== (string) $this->secret('Ulangi kata sandi')) {
                $this->error('Kata sandi tidak sama.');

                return self::FAILURE;
            }
        }

        $email = strtolower((string) ($this->option('email') ?: $existing?->email ?: "operator{$phone}@hotpay.local"));
        $emailTaken = User::where('email', $email)
            ->when($existing, fn ($q) => $q->where('user_id', '!=', $existing->user_id))
            ->exists();
        if ($emailTaken) {
            $this->error("Email {$email} sudah dipakai akun lain.");

            return self::FAILURE;
        }

        $attributes = [
            'full_name' => (string) ($this->option('name') ?: $existing?->full_name ?: 'Operator HotPay'),
            'email' => $email,
            'phone' => $phone,
            'role' => User::ROLE_OPERATOR,
            'is_active' => true,
            'is_verified' => true,
        ];
        if ($password !== null) {
            $attributes['password_hash'] = Hash::make($password);
        }

        if ($existing) {
            $existing->update($attributes);
            $operator = $existing->fresh();
            $this->info("Operator #{$operator->user_id} diperbarui: {$operator->full_name} ({$phone}).");
            if ($password !== null) {
                $operator->tokens()->delete(); // sesi lama dicabut karena kata sandi berubah
            }
        } else {
            $operator = User::create($attributes);
            $this->info("Operator #{$operator->user_id} dibuat: {$operator->full_name} ({$phone}).");
        }

        // Peringatan stok yang SUDAH berlaku langsung tersedia di aplikasi (KF10, notifikasi tertunda).
        $created = $notifications->reconcileFor($operator);
        if ($created > 0) {
            $this->line("{$created} notifikasi stok tertunda dibuat untuk operator ini.");
        }

        if (! $this->option('no-wa')) {
            if ($whatsapp->sendWelcome($operator)) {
                $whatsapp->sendDigest($operator);
                $this->info('WhatsApp sambutan dikirim ke ' . $phone . '.');
            } else {
                $this->warn('WhatsApp tidak terkirim (Fonnte belum aktif / nomor ditolak / OPERATOR_WA_ALERTS=false). Akun tetap dibuat.');
            }
        }

        return self::SUCCESS;
    }
}
