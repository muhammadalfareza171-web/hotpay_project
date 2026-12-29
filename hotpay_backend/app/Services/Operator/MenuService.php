<?php

namespace App\Services\Operator;

use App\Exceptions\ApiException;
use App\Models\AuditLog;
use App\Models\MachineSlot;
use App\Models\Product;
use App\Models\StockMovement;
use App\Models\User;
use App\Services\Operator\NotificationService;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

/** Menambah dan mengubah menu (produk) beserta slot mesin yang menampungnya. */
class MenuService
{
    /** @throws ApiException */
    protected function assertUniqueName(string $name, ?int $ignoreProductId = null): void
    {
        $normalized = mb_strtolower(trim($name));
        $exists = Product::query()
            ->when($ignoreProductId !== null, fn ($q) => $q->where('product_id', '!=', $ignoreProductId))
            ->whereRaw('LOWER(product_name) = ?', [$normalized])
            ->exists();

        if ($exists) {
            throw new ApiException("Nama menu \"{$name}\" sudah dipakai. Gunakan nama yang berbeda.", 422);
        }
    }

    /** Hapus hanya file unggahan operator (`products/...`); foto bawaan (`menu/...`, `assets/...`, URL) tidak disentuh. */
    protected function deleteUploadedPhoto(?string $path): void
    {
        if ($path && str_starts_with($path, 'products/')) {
            Storage::disk('public')->delete($path);
        }
    }

    /**
     * Menu baru ditempatkan di slot yang dipilih; stok slot di-reset ke 0 (tercatat sebagai adjustment).
     *
     * @param  array<string, mixed>  $data  hasil validasi
     */
    public function create(User $operator, array $data, ?UploadedFile $image = null): Product
    {
        $this->assertUniqueName((string) $data['product_name']);

        return DB::transaction(function () use ($operator, $data, $image) {
            // Slot yang dipilih sedang dipakai pesanan aktif: jangan diganti isinya.
            $target = MachineSlot::whereKey($data['slot_id'])->lockForUpdate()->first();
            if ($target && $target->product_id) {
                app(StockService::class)->assertNoActiveOrders($target, 'mengganti menu pada');
            }

            $imagePath = $image ? $image->store('products', 'public') : null;

            $product = Product::create([
                'product_name' => $data['product_name'],
                'category' => $data['category'] ?? 'Makanan Berat',
                'description' => $data['description'] ?? null,
                'full_description' => $data['description'] ?? null,
                'price' => $data['price'],
                'image_url' => $imagePath,
                'prep_time_sec' => $data['prep_time_sec'] ?? 180,
                'portion_size' => $data['portion_size'] ?? null,
                'is_active' => $data['is_active'] ?? true,
            ]);

            $slot = MachineSlot::whereKey($data['slot_id'])->lockForUpdate()->first();
            $before = (int) $slot->stock_qty;

            $slot->update([
                'product_id' => $product->product_id,
                'temperature' => $data['target_temp'] ?? 85,
                'stock_qty' => 0,
                'max_capacity' => $data['capacity'] ?? $slot->max_capacity,
                'low_stock_threshold' => $data['low_stock_threshold'] ?? $slot->low_stock_threshold,
                'updated_at' => now(),
            ]);

            if ($before > 0) {
                StockMovement::create([
                    'slot_id' => $slot->slot_id,
                    'user_id' => $operator->user_id,
                    'movement_type' => 'adjustment',
                    'qty_change' => -$before,
                    'stock_before' => $before,
                    'stock_after' => 0,
                    'note' => "Slot dialihkan ke menu baru: {$product->product_name}",
                    'created_at' => now(),
                ]);
            }

            app(NotificationService::class)->syncSlotStockNotification($slot->fresh(['product', 'machine']));

            AuditLog::record(
                action: 'PRODUCT_ADD',
                entityType: 'product',
                entityId: $product->product_id,
                description: "Menu baru: {$product->product_name} di slot {$slot->slot_code}",
                actorType: 'operator',
                userId: $operator->user_id
            );

            return $product;
        });
    }

    /**
     * @param  array<string, mixed>  $data  hasil validasi
     *
     * @throws ApiException
     */
    public function update(User $operator, Product $product, array $data, ?UploadedFile $image = null): void
    {
        $this->assertUniqueName((string) $data['product_name'], $product->product_id);

        // Validasi kapasitas SEBELUM menulis apa pun, agar produk & slot tidak setengah tersimpan.
        if (! empty($data['slot_id']) && isset($data['capacity'])) {
            $currentStock = (int) MachineSlot::whereKey($data['slot_id'])->value('stock_qty');
            if ($data['capacity'] < $currentStock) {
                throw new ApiException("Kapasitas ({$data['capacity']}) tidak boleh di bawah stok saat ini ({$currentStock}).", 422);
            }
        }

        $oldPrice = (int) round((float) $product->price);
        $oldImage = $product->image_url;

        DB::transaction(function () use ($operator, $product, $data, $image, $oldPrice, $oldImage) {
            $attrs = [
                'product_name' => $data['product_name'],
                'category' => $data['category'] ?? $product->category,
                'description' => $data['description'] ?? $product->description,
                'price' => $data['price'],
                'is_active' => $data['is_active'] ?? $product->is_active,
            ];
            if (array_key_exists('description', $data)) {
                $attrs['full_description'] = $data['description'];
            }
            if (array_key_exists('prep_time_sec', $data) && $data['prep_time_sec'] !== null) {
                $attrs['prep_time_sec'] = $data['prep_time_sec'];
            }
            if (array_key_exists('portion_size', $data)) {
                $attrs['portion_size'] = $data['portion_size'];
            }
            if ($image) {
                $attrs['image_url'] = $image->store('products', 'public');
            }
            $product->update($attrs);

            if ($image && $oldImage !== $product->image_url) {
                $this->deleteUploadedPhoto($oldImage);
            }

            $newPrice = (int) round((float) $product->price);
            if ($newPrice !== $oldPrice) {
                AuditLog::record(
                    action: 'PRODUCT_PRICE_CHANGE',
                    entityType: 'product',
                    entityId: $product->product_id,
                    description: "Harga {$product->product_name}: Rp " . number_format($oldPrice, 0, ',', '.')
                        . ' -> Rp ' . number_format($newPrice, 0, ',', '.'),
                    actorType: 'operator',
                    userId: $operator->user_id
                );
            }

            if (! empty($data['slot_id'])) {
                $targetSlot = MachineSlot::whereKey($data['slot_id'])->lockForUpdate()->first();

                if ($targetSlot && (int) $targetSlot->product_id !== (int) $product->product_id) {
                    // Slot tujuan dipakai menu lain & ada pesanan aktif, atau slot lama menu ini masih punya pesanan aktif.
                    if ($targetSlot->product_id) {
                        app(StockService::class)->assertNoActiveOrders($targetSlot, 'mengganti menu pada');
                    }
                    foreach (MachineSlot::where('product_id', $product->product_id)
                        ->where('slot_id', '!=', $targetSlot->slot_id)->get() as $old) {
                        app(StockService::class)->assertNoActiveOrders($old, 'memindahkan menu dari');
                    }
                }

                // Jika produk dipindah ke slot baru (KF08), lepaskan dari slot sebelumnya yang kosong/terkait.
                if ($targetSlot && (int) $targetSlot->product_id !== (int) $product->product_id) {
                    MachineSlot::where('product_id', $product->product_id)
                        ->where('machine_id', $targetSlot->machine_id)
                        ->where('slot_id', '!=', $targetSlot->slot_id)
                        ->update(['product_id' => null, 'stock_qty' => 0, 'updated_at' => now()]);
                }

                $slotUpdate = ['product_id' => $product->product_id, 'updated_at' => now()];

                if (isset($data['capacity'])) {
                    $slotUpdate['max_capacity'] = max((int) $data['capacity'], (int) $targetSlot->stock_qty);
                }
                if (isset($data['low_stock_threshold'])) {
                    $slotUpdate['low_stock_threshold'] = $data['low_stock_threshold'];
                }
                if (isset($data['target_temp'])) {
                    $slotUpdate['temperature'] = $data['target_temp'];
                }
                $targetSlot->update($slotUpdate);

                // Ambang batas / menu berubah: sesuaikan notifikasi stok.
                app(NotificationService::class)->syncSlotStockNotification($targetSlot->fresh(['product', 'machine']));
            }

            AuditLog::record(
                action: 'PRODUCT_UPDATE',
                entityType: 'product',
                entityId: $product->product_id,
                description: "Menu diperbarui: {$product->product_name}",
                actorType: 'operator',
                userId: $operator->user_id
            );
        });
    }

    /** Nonaktifkan atau hapus menu secara aman tanpa merusak histori transaksi. */
    public function deleteOrDeactivate(User $operator, Product $product): bool
    {
        return DB::transaction(function () use ($operator, $product) {
            foreach (MachineSlot::where('product_id', $product->product_id)->lockForUpdate()->get() as $slot) {
                app(StockService::class)->assertNoActiveOrders($slot, 'menghapus menu dari');
            }

            $hasTransactions = $product->transactionItems()->exists();
            $slotsBefore = MachineSlot::where('product_id', $product->product_id)->get();

            MachineSlot::where('product_id', $product->product_id)
                ->update(['product_id' => null, 'stock_qty' => 0, 'updated_at' => now()]);

            // Slot kini kosong: tutup notifikasi stok lama.
            foreach ($slotsBefore as $slot) {
                app(NotificationService::class)->syncSlotStockNotification($slot->fresh(['product', 'machine']));
            }

            if ($hasTransactions) {
                $product->update(['is_active' => false]);
                AuditLog::record(
                    action: 'PRODUCT_DEACTIVATE',
                    entityType: 'product',
                    entityId: $product->product_id,
                    description: "Menu {$product->product_name} dinonaktifkan (memiliki riwayat transaksi)",
                    actorType: 'operator',
                    userId: $operator->user_id
                );

                return false;
            }

            $name = $product->product_name;
            $id = $product->product_id;
            $imagePath = $product->image_url;
            $product->delete();
            $this->deleteUploadedPhoto($imagePath);

            AuditLog::record(
                action: 'PRODUCT_DELETE',
                entityType: 'product',
                entityId: $id,
                description: "Menu {$name} dihapus permanen",
                actorType: 'operator',
                userId: $operator->user_id
            );

            return true;
        });
    }
}
