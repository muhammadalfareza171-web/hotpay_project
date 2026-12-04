<?php

namespace App\Console\Commands;

use App\Models\User;
use App\Services\Whatsapp\OperatorWhatsappNotifier;
use Illuminate\Console\Command;

/** Daftar operator di database + status penerimaan WhatsApp. */
class ListOperators extends Command
{
    protected $signature = 'operator:list';

    protected $description = 'Tampilkan akun operator dan apakah nomornya menerima WhatsApp operasional';

    public function handle(OperatorWhatsappNotifier $whatsapp): int
    {
        $operators = User::operators()->orderBy('user_id')->get();

        if ($operators->isEmpty()) {
            $this->warn('Belum ada operator. Buat dengan: php artisan operator:create 08xxxxxxxxxx --name="Nama"');

            return self::SUCCESS;
        }

        $this->table(
            ['ID', 'Nama', 'Nomor', 'Aktif', 'Terima WA'],
            $operators->map(fn (User $u) => [
                $u->user_id,
                $u->full_name,
                $u->phone ?: '-',
                $u->is_active ? 'ya' : 'tidak',
                $u->is_active && $whatsapp->enabled() && $whatsapp->hasUsablePhone($u) ? 'ya' : 'tidak',
            ])->all()
        );

        return self::SUCCESS;
    }
}
