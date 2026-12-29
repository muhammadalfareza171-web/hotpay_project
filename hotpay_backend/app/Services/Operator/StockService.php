<?php

namespace App\Services\Operator;

use App\Exceptions\ApiException;
use App\Models\AuditLog;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Models\StockMovement;
use App\Models\TransactionItem;
use App\Models\User;
use Illuminate\Support\Facades\DB;

/** Pergerakan stok & pengaturan posisi tray/slot mesin oleh operator (KF08). */
class StockService
{
    public function __construct(protected NotificationService $notifications)
    {
    }

    /**
     * Isi slot tidak boleh diganti/ditukar selama ada pesanan aktif di slot itu: mesin mengambil
     * makanan berdasarkan slot_id, sehingga pelanggan bisa menerima menu yang salah.
     *
     * @throws ApiException
     */
    public function assertNoActiveOrders(MachineSlot $slot, string $action = 'mengubah isi'): void
    {
        $active = $slot->activeOrderQty();
        if ($active > 0) {
            throw new ApiException(
                "Tidak dapat {$action} tray {$slot->slot_code}: masih ada {$active} porsi pesanan aktif (dibayar / menunggu bayar). Tunggu hingga pesanan selesai.",
                409
            );
        }
    }

    /**
     * Tambah stok slot (restok cepat). Slot dikunci selama transaksi agar stok tidak tertimpa.
     *
     * @return array{slot_id: int, slot_code: string, stock_qty: int, capacity: int}
     *
     * @throws ApiException
     */
    public function restock(User $operator, int $slotId, int $addedQty): array
    {
        return DB::transaction(function () use ($operator, $slotId, $addedQty) {
            $slot = MachineSlot::whereKey($slotId)->lockForUpdate()->first();

            if (! $slot) {
                throw new ApiException('Slot tidak ditemukan.', 404);
            }

            if (! $slot->product_id) {
                throw new ApiException("Tray {$slot->slot_code} belum berisi menu. Pasang menu dulu sebelum restok.", 422);
            }

            $before = (int) $slot->stock_qty;
            $after = $before + $addedQty;

            if ($after > (int) $slot->max_capacity) {
                throw new ApiException(
                    "Stok melebihi kapasitas maksimal slot ({$slot->max_capacity}). Sisa ruang: " . ($slot->max_capacity - $before) . '.',
                    422
                );
            }

            $slot->update(['stock_qty' => $after, 'updated_at' => now()]);

            StockMovement::create([
                'slot_id' => $slot->slot_id,
                'user_id' => $operator->user_id,
                'movement_type' => 'restock',
                'qty_change' => $addedQty,
                'stock_before' => $before,
                'stock_after' => $after,
                'note' => 'Restok dari aplikasi operator',
                'created_at' => now(),
            ]);

            AuditLog::record(
                action: 'STOCK_RESTOCK',
                entityType: 'machine_slot',
                entityId: $slot->slot_id,
                description: "Restok slot {$slot->slot_code}: +{$addedQty} (total {$after})",
                actorType: 'operator',
                userId: $operator->user_id
            );

            $this->notifications->syncSlotStockNotification($slot->fresh());

            return [
                'slot_id' => $slot->slot_id,
                'slot_code' => $slot->slot_code,
                'stock_qty' => $after,
                'capacity' => (int) $slot->max_capacity,
            ];
        });
    }

    /** Jumlah porsi yang sedang dicadangkan oleh transaksi pending (belum kedaluwarsa). */
    public function reservedQty(MachineSlot $slot): int
    {
        return (int) TransactionItem::query()
            ->where('slot_id', $slot->slot_id)
            ->whereHas('transaction', fn ($q) => $q->where('status', 'pending')->where('expired_at', '>', now()))
            ->sum('quantity');
    }

    /** @throws ApiException */
    protected function assertNotBelowReserved(MachineSlot $slot, int $newStock): void
    {
        $reserved = $this->reservedQty($slot);
        if ($newStock < $reserved) {
            throw new ApiException(
                "Stok tray {$slot->slot_code} tidak boleh kurang dari {$reserved} porsi yang sedang dicadangkan pesanan menunggu pembayaran.",
                409
            );
        }
    }

    /**
     * Setel jumlah stok slot secara langsung (naik maupun turun) dan catat pergerakan stok.
     *
     * @return array{slot_id: int, slot_code: string, stock_qty: int, capacity: int}
     *
     * @throws ApiException
     */
    public function setStock(User $operator, int $slotId, int $stockQty, ?string $note = null): array
    {
        return DB::transaction(function () use ($operator, $slotId, $stockQty, $note) {
            $slot = MachineSlot::whereKey($slotId)->lockForUpdate()->first();
            if (! $slot) {
                throw new ApiException('Slot tidak ditemukan.', 404);
            }

            if (! $slot->product_id) {
                throw new ApiException("Tray {$slot->slot_code} belum berisi menu. Pasang menu dulu sebelum mengatur stok.", 422);
            }

            if ($stockQty < 0 || $stockQty > (int) $slot->max_capacity) {
                throw new ApiException("Jumlah stok harus antara 0 dan {$slot->max_capacity}.", 422);
            }

            $this->assertNotBelowReserved($slot, $stockQty);

            $before = (int) $slot->stock_qty;
            $delta = $stockQty - $before;

            $slot->update(['stock_qty' => $stockQty, 'updated_at' => now()]);

            if ($delta !== 0) {
                StockMovement::create([
                    'slot_id' => $slot->slot_id,
                    'user_id' => $operator->user_id,
                    'movement_type' => $delta > 0 ? 'restock' : 'adjustment',
                    'qty_change' => $delta,
                    'stock_before' => $before,
                    'stock_after' => $stockQty,
                    'note' => $note ?: 'Pembaruan stok slot oleh operator',
                    'created_at' => now(),
                ]);
            }

            AuditLog::record(
                action: 'SLOT_STOCK_UPDATE',
                entityType: 'machine_slot',
                entityId: $slot->slot_id,
                description: "Stok slot {$slot->slot_code} diubah {$before} -> {$stockQty}",
                actorType: 'operator',
                userId: $operator->user_id
            );

            $this->notifications->syncSlotStockNotification($slot->fresh());

            return [
                'slot_id' => $slot->slot_id,
                'slot_code' => $slot->slot_code,
                'stock_qty' => $stockQty,
                'capacity' => (int) $slot->max_capacity,
            ];
        });
    }

    /**
     * Atur posisi / konfigurasi tray/slot (produk, kode slot, kapasitas, ambang batas, suhu, status).
     *
     * @param  array<string, mixed>  $data
     *
     * @throws ApiException
     */
    public function updateSlot(User $operator, int $slotId, array $data): MachineSlot
    {
        return DB::transaction(function () use ($operator, $slotId, $data) {
            $slot = MachineSlot::whereKey($slotId)->lockForUpdate()->first();
            if (! $slot) {
                throw new ApiException('Slot tidak ditemukan.', 404);
            }

            $newCapacity = array_key_exists('max_capacity', $data)
                ? (int) $data['max_capacity']
                : (int) $slot->max_capacity;
            $newStock = array_key_exists('stock_qty', $data)
                ? (int) $data['stock_qty']
                : (int) $slot->stock_qty;

            if ($newStock > $newCapacity) {
                throw new ApiException("Stok ({$newStock}) tidak boleh melebihi kapasitas tray ({$newCapacity}).", 422);
            }

            if (! empty($data['slot_code']) && $data['slot_code'] !== $slot->slot_code) {
                $exists = MachineSlot::where('machine_id', $slot->machine_id)
                    ->where('slot_code', $data['slot_code'])
                    ->where('slot_id', '!=', $slot->slot_id)
                    ->exists();
                if ($exists) {
                    throw new ApiException("Kode slot {$data['slot_code']} sudah dipakai pada mesin ini.", 422);
                }
            }

            if (array_key_exists('product_id', $data) && $data['product_id'] !== null) {
                if (! Product::whereKey($data['product_id'])->exists()) {
                    throw new ApiException('Produk tidak ditemukan.', 404);
                }
            }

            if (array_key_exists('is_active', $data) && ! $data['is_active'] && $slot->is_active) {
                $this->assertNoActiveOrders($slot, 'menonaktifkan');
            }

            $productChanging = array_key_exists('product_id', $data) && (int) $data['product_id'] !== (int) $slot->product_id;
            if ($productChanging) {
                $this->assertNoActiveOrders($slot, $data['product_id'] === null ? 'mengosongkan' : 'mengganti menu pada');
                if ($data['product_id'] === null) {
                    $newStock = 0;
                }
            }

            $beforeStock = (int) $slot->stock_qty;
            if ($newStock < $beforeStock) {
                $this->assertNotBelowReserved($slot, $newStock);
            }

            $updates = ['updated_at' => now()];
            foreach (['slot_code', 'product_id', 'low_stock_threshold', 'temperature', 'is_active'] as $field) {
                if (array_key_exists($field, $data)) {
                    $updates[$field] = $data[$field];
                }
            }
            $updates['max_capacity'] = $newCapacity;
            $updates['stock_qty'] = $newStock;

            $slot->update($updates);

            if ($newStock !== $beforeStock) {
                $delta = $newStock - $beforeStock;
                StockMovement::create([
                    'slot_id' => $slot->slot_id,
                    'user_id' => $operator->user_id,
                    'movement_type' => $delta > 0 ? 'restock' : 'adjustment',
                    'qty_change' => $delta,
                    'stock_before' => $beforeStock,
                    'stock_after' => $newStock,
                    'note' => 'Penyesuaian konfigurasi tray',
                    'created_at' => now(),
                ]);
            }

            AuditLog::record(
                action: 'SLOT_TRAY_UPDATE',
                entityType: 'machine_slot',
                entityId: $slot->slot_id,
                description: "Konfigurasi tray/slot {$slot->slot_code} diperbarui",
                actorType: 'operator',
                userId: $operator->user_id
            );

            $fresh = $slot->fresh(['product', 'machine']);
            $this->notifications->syncSlotStockNotification($fresh);

            return $fresh;
        });
    }

    /**
     * Tukar posisi dua tray/slot pada mesin yang sama (KF08: mengatur posisi tray).
     *
     * @return array{slot_a: MachineSlot, slot_b: MachineSlot}
     *
     * @throws ApiException
     */
    public function swapSlots(User $operator, int $slotAId, int $slotBId): array
    {
        if ($slotAId === $slotBId) {
            throw new ApiException('Pilih dua tray yang berbeda untuk ditukar.', 422);
        }

        return DB::transaction(function () use ($operator, $slotAId, $slotBId) {
            $firstId = min($slotAId, $slotBId);
            $secondId = max($slotAId, $slotBId);

            $locked = MachineSlot::whereIn('slot_id', [$firstId, $secondId])
                ->orderBy('slot_id')
                ->lockForUpdate()
                ->get()
                ->keyBy('slot_id');

            $slotA = $locked->get($slotAId);
            $slotB = $locked->get($slotBId);

            if (! $slotA || ! $slotB) {
                throw new ApiException('Salah satu tray/slot tidak ditemukan.', 404);
            }

            if ((int) $slotA->machine_id !== (int) $slotB->machine_id) {
                throw new ApiException('Penukaran posisi tray hanya dapat dilakukan pada mesin yang sama.', 422);
            }

            $this->assertNoActiveOrders($slotA, 'menukar');
            $this->assertNoActiveOrders($slotB, 'menukar');

            $snapshotA = [
                'product_id' => $slotA->product_id,
                'stock_qty' => (int) $slotA->stock_qty,
                'max_capacity' => (int) $slotA->max_capacity,
                'low_stock_threshold' => (int) $slotA->low_stock_threshold,
                'temperature' => (int) $slotA->temperature,
                'is_active' => (bool) $slotA->is_active,
            ];

            $snapshotB = [
                'product_id' => $slotB->product_id,
                'stock_qty' => (int) $slotB->stock_qty,
                'max_capacity' => (int) $slotB->max_capacity,
                'low_stock_threshold' => (int) $slotB->low_stock_threshold,
                'temperature' => (int) $slotB->temperature,
                'is_active' => (bool) $slotB->is_active,
            ];

            $slotA->update($snapshotB + ['updated_at' => now()]);
            $slotB->update($snapshotA + ['updated_at' => now()]);

            if ($snapshotA['stock_qty'] !== $snapshotB['stock_qty']) {
                StockMovement::create([
                    'slot_id' => $slotA->slot_id,
                    'user_id' => $operator->user_id,
                    'movement_type' => 'adjustment',
                    'qty_change' => $snapshotB['stock_qty'] - $snapshotA['stock_qty'],
                    'stock_before' => $snapshotA['stock_qty'],
                    'stock_after' => $snapshotB['stock_qty'],
                    'note' => "Posisi tray ditukar dengan {$slotB->slot_code}",
                    'created_at' => now(),
                ]);
                StockMovement::create([
                    'slot_id' => $slotB->slot_id,
                    'user_id' => $operator->user_id,
                    'movement_type' => 'adjustment',
                    'qty_change' => $snapshotA['stock_qty'] - $snapshotB['stock_qty'],
                    'stock_before' => $snapshotB['stock_qty'],
                    'stock_after' => $snapshotA['stock_qty'],
                    'note' => "Posisi tray ditukar dengan {$slotA->slot_code}",
                    'created_at' => now(),
                ]);
            }

            AuditLog::record(
                action: 'SLOT_TRAY_SWAP',
                entityType: 'machine_slot',
                entityId: $slotA->slot_id,
                description: "Menukar posisi tray {$slotA->slot_code} <-> {$slotB->slot_code}",
                actorType: 'operator',
                userId: $operator->user_id
            );

            // Tutup episode peringatan menu lama di kedua slot agar peringatan baru memakai nama menu baru.
            $this->notifications->resolveFor($slotA, NotificationService::TYPES);
            $this->notifications->resolveFor($slotB, NotificationService::TYPES);

            $freshA = $slotA->fresh(['product', 'machine']);
            $freshB = $slotB->fresh(['product', 'machine']);
            $this->notifications->syncSlotStockNotification($freshA);
            $this->notifications->syncSlotStockNotification($freshB);

            return ['slot_a' => $freshA, 'slot_b' => $freshB];
        });
    }
}
