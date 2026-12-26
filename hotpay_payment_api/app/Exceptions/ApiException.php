<?php

namespace App\Exceptions;

use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use RuntimeException;

/**
 * Kegagalan aturan bisnis yang harus dijawab sebagai respons JSON standar
 * ({status: "error", message, errors?}).
 *
 * Dilempar dari service/controller; bila dilempar di dalam DB::transaction(),
 * seluruh perubahan otomatis di-rollback. Tidak dicatat ke log (lihat bootstrap/app.php).
 */
class ApiException extends RuntimeException
{
    public function __construct(
        string $message,
        protected int $statusCode = 400,
        protected mixed $errors = null,
    ) {
        parent::__construct($message);
    }

    public function render(): JsonResponse
    {
        return ApiResponse::error($this->getMessage(), $this->statusCode, $this->errors);
    }
}
