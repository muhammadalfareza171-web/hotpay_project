<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Notification extends Model
{
    use HasFactory;

    protected $table = 'notifications';
    protected $primaryKey = 'notification_id';
    public $timestamps = false; // created_at, read_at

    protected $fillable = [
        'user_id',
        'machine_id',
        'slot_id',
        'type',
        'title',
        'message',
        'is_read',
        'created_at',
        'read_at',
        'resolved_at',
        'snoozed_until',
    ];

    protected $casts = [
        'is_read' => 'boolean',
        'created_at' => 'datetime',
        'read_at' => 'datetime',
        'resolved_at' => 'datetime',
        'snoozed_until' => 'datetime',
    ];

    public function user()
    {
        return $this->belongsTo(User::class, 'user_id', 'user_id');
    }

    public function machine()
    {
        return $this->belongsTo(Machine::class, 'machine_id', 'machine_id');
    }

    public function slot()
    {
        return $this->belongsTo(MachineSlot::class, 'slot_id', 'slot_id');
    }
}
