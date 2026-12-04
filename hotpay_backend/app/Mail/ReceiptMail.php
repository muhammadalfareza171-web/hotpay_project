<?php

namespace App\Mail;

use App\Models\Transaction;
use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;

/** E-struk transaksi HotPay yang dikirim ke email pelanggan. */
class ReceiptMail extends Mailable
{
    public function __construct(public Transaction $transaction)
    {
    }

    public function envelope(): Envelope
    {
        return new Envelope(
            subject: 'E-Struk HotPay #' . substr($this->transaction->order_code, -6),
        );
    }

    public function content(): Content
    {
        $trx = $this->transaction;
        $locale = fn ($date) => $date
            ? $date->copy()->timezone('Asia/Jakarta')->locale('id')->translatedFormat('d M Y, H:i') . ' WIB'
            : '-';

        return new Content(
            view: 'emails.receipt',
            with: [
                'trx' => $trx,
                'label' => '#' . substr($trx->order_code, -6),
                'time' => $locale($trx->paid_at ?? $trx->created_at),
                'total' => 'Rp ' . number_format((float) $trx->total_amount, 0, ',', '.'),
                'items' => $trx->items,
                'machine' => $trx->machine,
                'method' => $trx->payment?->payment_method ?? 'QRIS',
            ],
        );
    }
}
