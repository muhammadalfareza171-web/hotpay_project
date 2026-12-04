<?php

use App\Http\Controllers\Api\Device\DeviceController;
use Illuminate\Support\Facades\Route;

/*
| Perangkat IoT (ESP32 / Arduino / PLC). Wajib header X-Hardware-Key.
*/

Route::prefix('device')->middleware('hardware')->group(function () {
    Route::post('/heartbeat/{machineCode}', [DeviceController::class, 'heartbeat']);
    Route::get('/{machineCode}/pending-command', [DeviceController::class, 'getPendingCommand']);
    Route::post('/process/{processId}/status', [DeviceController::class, 'updateProcessStatus'])->whereNumber('processId');
    Route::get('/{machineCode}/slots', [DeviceController::class, 'getSlots']);
});
