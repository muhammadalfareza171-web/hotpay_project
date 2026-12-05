<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** Bentuk JSON sesuai OrderModel di Flutter. */
class OrderResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        $processStatus = $this->process?->status;

        $flutterStatus = match (true) {
            $this->status === 'pending' => 'pendingPayment',
            $this->status === 'completed' => 'completed',
            in_array($this->status, ['failed', 'cancelled', 'expired'], true) => 'cancelled',
            $processStatus === 'ready_for_pickup' => 'ready',
            default => 'cooking', // paid / processing
        };

        $first = $this->items->first();
        $slotCode = $first?->slot?->slot_code;

        return [
            'orderId' => '#' . substr($this->order_code, -6),
            'orderCode' => $this->order_code,
            'totalAmount' => (int) round((float) $this->total_amount),
            'orderTime' => $this->created_at
                ? $this->created_at->copy()->locale('id')->translatedFormat('d M Y, H:i') . ' WIB'
                : '',
            'completedTime' => ($done = $this->process?->completed_at ?? $this->process?->dispensed_at)
                ? $done->copy()->locale('id')->translatedFormat('d M Y, H:i') . ' WIB'
                : null,
            'paidTime' => $this->paid_at
                ? $this->paid_at->copy()->locale('id')->translatedFormat('d M Y, H:i') . ' WIB'
                : null,
            'createdAt' => $this->created_at?->toIso8601String(),
            'paidAt' => $this->paid_at?->toIso8601String(),
            'kioskName' => $this->machine?->machine_name,
            'kioskLocation' => $this->machine?->location,
            'machineCode' => $this->machine?->machine_code,
            'dispenserSlot' => $slotCode ? "Slot {$slotCode}" : null,
            'paymentMethod' => $this->payment?->payment_method,
            'rrnTid' => $this->payment?->gateway_reference,
            // mock | sandbox | production. Struk resmi hanya untuk production.
            'paymentEnvironment' => $this->payment?->environment ?? 'production',
            'isSimulation' => ($this->payment?->environment ?? 'production') !== 'production',
            'status' => $flutterStatus,
            'rawStatus' => $this->status,
            'items' => $this->items->map(fn ($item) => [
                'item' => [
                    'id' => (string) $item->product_id,
                    'name' => $item->product?->product_name ?? 'Menu HotPay',
                    'price' => (int) round((float) $item->unit_price),
                    'imageAsset' => PublicUrl::make($item->product?->image_url),
                    'category' => $item->product?->category ?? 'Makanan Berat',
                    'description' => $item->product?->description ?? '',
                    'portionWeight' => $item->product?->portion_size,
                    'temperature' => ($t = $item->slot?->temperature) ? $t . '°C' : null,
                ],
                'quantity' => (int) $item->quantity,
                'totalPrice' => (int) round((float) $item->subtotal),
            ])->values(),
            'process' => $this->process ? [
                'status' => $this->process->status,
                'heating_started_at' => $this->process->heating_started_at,
                'dispensed_at' => $this->process->dispensed_at,
                'completed_at' => $this->process->completed_at,
            ] : null,
        ];
    }
}
