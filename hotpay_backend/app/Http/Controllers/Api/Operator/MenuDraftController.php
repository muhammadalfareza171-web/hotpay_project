<?php

namespace App\Http\Controllers\Api\Operator;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicUrl;
use App\Models\MenuDraft;
use App\Services\Operator\MenuService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\Validator;

/**
 * Draf menu baru: simpan, ubah, hapus, dan aktifkan (jadikan menu utama).
 * Dilindungi auth:sanctum + role:operator.
 */
class MenuDraftController extends Controller
{
    public function __construct(protected MenuService $menu)
    {
    }

    public function index(): JsonResponse
    {
        $drafts = MenuDraft::orderByDesc('updated_at')->get()->map(fn (MenuDraft $d) => $this->present($d))->values();

        return ApiResponse::success($drafts, 'Daftar draf menu.');
    }

    public function store(Request $request): JsonResponse
    {
        $data = $this->validateDraft($request);
        $draft = MenuDraft::create($data + ['user_id' => $request->user()->user_id]);
        $this->storeImage($request, $draft);

        return ApiResponse::success($this->present($draft->fresh()), 'Draf menu disimpan.', 201);
    }

    public function update(Request $request, int $draftId): JsonResponse
    {
        $draft = MenuDraft::find($draftId);
        if (! $draft) {
            return ApiResponse::error('Draf tidak ditemukan.', 404);
        }

        $draft->update($this->validateDraft($request));
        $this->storeImage($request, $draft);

        return ApiResponse::success($this->present($draft->fresh()), 'Draf menu diperbarui.');
    }

    public function destroy(int $draftId): JsonResponse
    {
        $draft = MenuDraft::find($draftId);
        if (! $draft) {
            return ApiResponse::error('Draf tidak ditemukan.', 404);
        }

        $this->deleteImage($draft);
        $draft->delete();

        return ApiResponse::success(['draft_id' => $draftId], 'Draf dihapus.');
    }

    /**
     * Jadikan draf sebagai menu utama. Nilai pada request menimpa nilai draf,
     * sisanya diambil dari draf itu sendiri. Draf dihapus setelah menu berhasil dibuat.
     */
    public function publish(Request $request, int $draftId): JsonResponse
    {
        $draft = MenuDraft::find($draftId);
        if (! $draft) {
            return ApiResponse::error('Draf tidak ditemukan.', 404);
        }

        $keys = ['product_name', 'category', 'description', 'price', 'slot_id', 'prep_time_sec', 'portion_size', 'target_temp', 'capacity', 'low_stock_threshold', 'is_active'];
        $input = array_merge(
            $draft->toMenuInput(),
            array_filter($request->only($keys), fn ($v) => $v !== null && $v !== '')
        );
        if ($request->hasFile('image')) {
            $input['image'] = $request->file('image');
        }

        $data = Validator::make($input, [
            'product_name' => 'required|string|min:3|max:100',
            'category' => 'nullable|string|max:50',
            'description' => 'nullable|string|max:1000',
            'price' => 'required|numeric|min:1|max:10000000',
            'slot_id' => 'required|integer|exists:machine_slots,slot_id',
            'prep_time_sec' => 'nullable|integer|min:0|max:3600',
            'portion_size' => 'nullable|string|max:80',
            'target_temp' => 'nullable|integer|min:30|max:120',
            'capacity' => 'nullable|integer|min:1|max:1000',
            'low_stock_threshold' => 'nullable|integer|min:0|max:1000',
            'is_active' => 'nullable|boolean',
            'image' => 'nullable|image|mimes:jpg,jpeg,png,webp|max:5120',
        ], [
            'product_name.required' => 'Nama menu belum diisi.',
            'product_name.min' => 'Nama menu minimal 3 karakter.',
            'price.required' => 'Harga jual belum diisi.',
            'slot_id.required' => 'Pilih slot baki terlebih dahulu.',
        ])->validate();

        $upload = $request->file('image');
        $product = $this->menu->create($request->user(), $data, $upload);

        // Tidak ada foto baru: pakai foto draf (disalin ke folder produk).
        if (! $upload && $draft->image_path && Storage::disk('public')->exists($draft->image_path)) {
            $target = 'products/' . basename($draft->image_path);
            Storage::disk('public')->copy($draft->image_path, $target);
            $product->update(['image_url' => $target]);
        }

        $this->deleteImage($draft);
        $draft->delete();

        return ApiResponse::success(['product_id' => $product->product_id], 'Draf berhasil dijadikan menu utama.', 201);
    }

    // ------------------------------------------------------------------ helper

    /** @return array<string, mixed> */
    private function validateDraft(Request $request): array
    {
        return $request->validate([
            'product_name' => 'required|string|max:100',
            'category' => 'nullable|string|max:50',
            'description' => 'nullable|string|max:1000',
            'price' => 'nullable|numeric|min:0|max:10000000',
            'slot_id' => 'nullable|integer|exists:machine_slots,slot_id',
            'prep_time_sec' => 'nullable|integer|min:0|max:3600',
            'portion_size' => 'nullable|string|max:80',
            'target_temp' => 'nullable|integer|min:30|max:120',
            'capacity' => 'nullable|integer|min:1|max:1000',
            'low_stock_threshold' => 'nullable|integer|min:0|max:1000',
            'is_active' => 'nullable|boolean',
            'image' => 'nullable|image|mimes:jpg,jpeg,png,webp|max:5120',
        ]);
    }

    private function storeImage(Request $request, MenuDraft $draft): void
    {
        $file = $request->file('image');
        if (! $file) {
            return;
        }
        $this->deleteImage($draft);
        $draft->update(['image_path' => $file->store('drafts', 'public')]);
    }

    private function deleteImage(MenuDraft $draft): void
    {
        if ($draft->image_path) {
            Storage::disk('public')->delete($draft->image_path);
        }
    }

    /** @return array<string, mixed> */
    private function present(MenuDraft $d): array
    {
        return [
            'draft_id' => $d->draft_id,
            'product_name' => $d->product_name,
            'category' => $d->category,
            'description' => $d->description,
            'price' => $d->price !== null ? (int) round((float) $d->price) : null,
            'slot_id' => $d->slot_id,
            'prep_time_sec' => $d->prep_time_sec,
            'portion_size' => $d->portion_size,
            'target_temp' => $d->target_temp,
            'capacity' => $d->capacity,
            'low_stock_threshold' => $d->low_stock_threshold,
            'is_active' => (bool) $d->is_active,
            'image_url' => PublicUrl::make($d->image_path),
            'has_image' => $d->image_path !== null,
            'updated_at' => $d->updated_at?->toIso8601String(),
        ];
    }
}
