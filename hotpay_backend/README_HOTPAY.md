# HotPay Backend: setup

1. `.env` (sudah ada di proyek kamu). Tambahkan baris berikut bila belum ada:
   ```
   APP_TIMEZONE=Asia/Jakarta
   OPERATOR_NAME="Nama Operator"
   OPERATOR_PHONE=08xxxxxxxxxx
   OPERATOR_PASSWORD=kata-sandi-kuat-min-8
   HARDWARE_API_KEY=string-acak-panjang
   PAYMENT_ALLOW_SIMULATION=false
   ```
2. Database MySQL `hotpay` sudah ada → cukup:
   ```
   php artisan migrate        # aman: tidak menimpa tabel yang sudah ada, hanya menambah kolom/tabel yang kurang
   php artisan db:seed        # menambah menu, mesin, slot, akun operator (tidak menimpa data yang ada)
   php artisan storage:link   # agar foto menu bisa diakses
   php artisan serve --host=0.0.0.0 --port=8000
   php artisan test           # tes otomatis (SQLite in-memory)
   ```
3. Foto menu: file di `storage/app/public/menu/` sudah ada dan dipakai oleh seeder (setelah `storage:link`).
4. Midtrans sandbox: bayar QRIS lewat https://simulator.sandbox.midtrans.com/qris/index
   Webhook (opsional, butuh URL publik / ngrok): `POST {URL}/api/midtrans/notification`.
   Tanpa webhook, status tetap terdeteksi karena aplikasi polling tiap 3 detik ke Midtrans lewat backend.
5. Flutter: emulator Android otomatis memakai `http://10.0.2.2:8000/api`.
   HP asli: `flutter run --dart-define=API_BASE_URL=http://IP-LAPTOP:8000/api`
