<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Machine extends Model
{
    use HasFactory;

    protected $table = 'machines';
    protected $primaryKey = 'machine_id';
    public $timestamps = false; // created_at exists, updated_at doesn't in machines table

    protected $fillable = [
        'machine_code',
        'machine_name',
        'location',
        'status',
        'last_seen_at',
        'temperature_c',
        'network_ms',
        'created_at',
    ];

    protected $casts = [
        'last_seen_at' => 'datetime',
        'created_at' => 'datetime',
    ];

    /** Tandai mesin baru saja terlihat (dipanggil oleh setiap sinyal dari perangkat). */
    public function markSeen(array $telemetry = []): void
    {
        $this->update(array_merge(['status' => 'online', 'last_seen_at' => now()], $telemetry));
    }

    /** Mesin fisik benar-benar mengirim sinyal dalam jendela waktu. */
    public function isLive(): bool
    {
        $window = (int) config('hardware.alive_window_seconds', 120);

        return $this->last_seen_at !== null && $this->last_seen_at->gt(now()->subSeconds($window));
    }

    /** Dianggap online untuk pelanggan/operator: live, atau mode simulasi (bukan production). */
    public function isOnline(): bool
    {
        return $this->isLive() || $this->isSimulatedOnline();
    }

    public function isSimulatedOnline(): bool
    {
        return ! app()->isProduction() && (bool) config('hardware.simulate_online', false);
    }

    /** @return array{status: string, is_online: bool, is_live: bool, is_simulated: bool, last_seen_at: ?string, seconds_since_seen: ?int, message: string} */
    public function connection(): array
    {
        $live = $this->isLive();
        $simulated = ! $live && $this->isSimulatedOnline();
        $online = $live || $simulated;

        return [
            'status' => $online ? 'ONLINE' : 'OFFLINE',
            'is_online' => $online,
            'is_live' => $live,
            'is_simulated' => $simulated,
            'last_seen_at' => $this->last_seen_at?->toIso8601String(),
            'seconds_since_seen' => $this->last_seen_at ? (int) $this->last_seen_at->diffInSeconds(now(), true) : null,
            'message' => match (true) {
                $live => 'Mesin terhubung',
                $simulated => 'Mode simulasi (tanpa mesin fisik)',
                $this->last_seen_at === null => 'Mesin belum pernah terhubung',
                default => 'Mesin tidak mengirim sinyal',
            },
        ];
    }

    public function slots()
    {
        return $this->hasMany(MachineSlot::class, 'machine_id', 'machine_id');
    }

    public function transactions()
    {
        return $this->hasMany(Transaction::class, 'machine_id', 'machine_id');
    }

    public function processes()
    {
        return $this->hasMany(MachineProcess::class, 'machine_id', 'machine_id');
    }

    public function notifications()
    {
        return $this->hasMany(Notification::class, 'machine_id', 'machine_id');
    }
}
