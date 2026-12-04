<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class PaymentCallback extends Model
{
    use HasFactory;

    protected $table = 'payment_callbacks';
    protected $primaryKey = 'callback_id';
    public $timestamps = false; // received_at and processed_at

    protected $fillable = [
        'payment_id',
        'gateway_reference',
        'gateway_status',
        'payload',
        'signature_valid',
        'verification_status',
        'note',
        'received_at',
        'processed_at',
    ];

    protected $casts = [
        'payload' => 'array',
        'signature_valid' => 'boolean',
        'received_at' => 'datetime',
        'processed_at' => 'datetime',
    ];

    public function payment()
    {
        return $this->belongsTo(Payment::class, 'payment_id', 'payment_id');
    }
}
