@echo off
setlocal
cd /d "%~dp0"

echo [INFO] Menghentikan container HotPay Payment API...
docker compose stop
echo [INFO] Container berhasil dihentikan. (Data database tetap aman di volume Docker.)
echo.
pause
