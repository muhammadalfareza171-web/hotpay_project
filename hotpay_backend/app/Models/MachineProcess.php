<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class MachineProcess extends Model
{
    use HasFactory;

    protected $table = 'machine_processes';
    protected $primaryKey = 'process_id';
    public $timestamps = false; // queued_at, heating_started_at, dispensed_at, completed_at, updated_at

    protected $fillable = [
        'transaction_id',
        'machine_id',
        'status',
        'error_message',
        'queued_at',
        'heating_started_at',
        'dispensed_at',
        'completed_at',
        'updated_at',
    ];

    protected $casts = [
        'queued_at' => 'datetime',
        'heating_started_at' => 'datetime',
        'dispensed_at' => 'datetime',
        'completed_at' => 'datetime',
        'updated_at' => 'datetime',
    ];

    public function transaction()
    {
        return $this->belongsTo(Transaction::class, 'transaction_id', 'transaction_id');
    }

    public function machine()
    {
        return $this->belongsTo(Machine::class, 'machine_id', 'machine_id');
    }
}
