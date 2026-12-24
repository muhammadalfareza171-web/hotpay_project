<?php

namespace Tests\Unit;

use App\Support\ApiResponse;
use Tests\TestCase;

/**
 * Unit Test #7 - ApiResponse (format standar respons JSON sukses dan error).
 * Jalankan: php artisan test --filter=ApiResponseFormatTest
 */
class ApiResponseFormatTest extends TestCase
{
    public function test_success_memakai_status_200_dan_menyertakan_data(): void
    {
        $response = ApiResponse::success(['id' => 1], 'Berhasil.');
        $json = $response->getData(true);

        $this->assertEquals(200, $response->getStatusCode());
        $this->assertEquals('success', $json['status']);
        $this->assertEquals('Berhasil.', $json['message']);
        $this->assertEquals(['id' => 1], $json['data']);
    }

    public function test_success_tanpa_data_tidak_memuat_kunci_data(): void
    {
        $json = ApiResponse::success(null, 'Dihapus.', 201)->getData(true);

        $this->assertFalse(array_key_exists('data', $json));
        $this->assertCount(2, $json);
    }

    public function test_error_bawaan_status_400(): void
    {
        $response = ApiResponse::error();

        $this->assertEquals(400, $response->getStatusCode());
        $this->assertEquals('error', $response->getData(true)['status']);
    }

    public function test_error_menyertakan_detail_errors_bila_diberikan(): void
    {
        $response = ApiResponse::error('Tidak valid.', 422, ['email' => ['Wajib diisi.']]);
        $json = $response->getData(true);

        $this->assertEquals(422, $response->getStatusCode());
        $this->assertNotNull($json['errors']);
        $this->assertEquals(['Wajib diisi.'], $json['errors']['email']);
    }
}
