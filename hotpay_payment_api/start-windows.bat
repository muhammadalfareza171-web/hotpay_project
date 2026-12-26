@echo off
setlocal
cd /d "%~dp0"

echo ========================================================
echo   HotPay Payment API - Docker Launcher (Windows)
echo ========================================================
echo.

REM 1. Pastikan Docker Engine aktif
docker info >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Docker Desktop belum berjalan atau belum terinstall.
    echo Buka Docker Desktop dan tunggu sampai status "Engine running", lalu coba lagi.
    pause
    exit /b 1
)

REM 2. Buat file .env dari .env.docker.example jika belum ada
if not exist ".env" (
    copy ".env.docker.example" ".env" >nul
    echo [INFO] File .env dibuat otomatis dari .env.docker.example
)

REM 3. Isi APP_KEY otomatis jika masih kosong (tanpa perlu install PHP di Windows)
powershell -NoProfile -Command "$c = Get-Content '.env' -Raw; if ($c -match '(?m)^APP_KEY=\s*$') { $bytes = New-Object byte[] 32; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes); $key = 'base64:' + [Convert]::ToBase64String($bytes); $c = $c -replace '(?m)^APP_KEY=\s*$', ('APP_KEY=' + $key); Set-Content '.env' -Value $c -NoNewline; Write-Host '[INFO] APP_KEY baru berhasil dibuat di .env' }"

echo [INFO] Membangun image Docker (pertama kali butuh 1-3 menit)...
docker compose build app
if errorlevel 1 (
    echo [ERROR] Gagal membangun image Docker.
    pause
    exit /b 1
)

echo [INFO] Menyalakan container Nginx, PHP-FPM, Scheduler, dan MySQL...
docker compose up -d --no-build
if errorlevel 1 (
    echo [ERROR] Gagal menjalankan container Docker.
    pause
    exit /b 1
)

echo.
echo [INFO] Menunggu migrasi database selesai...
timeout /t 8 /nobreak >nul

echo ========================================================
echo   HotPay Payment API sudah berjalan!
echo   - Health Check : http://localhost:8001/api/health
echo   - Base API URL : http://localhost:8001/api
echo   - MySQL Docker : 127.0.0.1:3307 (db: hotpay_payment)
echo   - Matikan      : jalankan stop-windows.bat
echo ========================================================
echo.
pause
