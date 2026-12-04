# Setup Backend HotPay (Laravel + MySQL + Fonnte + Midtrans Sandbox)

> Struktur kode (customer / operator / device / webhook): lihat [`STRUKTUR_BACKEND.md`](STRUKTUR_BACKEND.md).

## 1. Database
1. Buat database MySQL `hotpay` (utf8mb4).
2. Isi `.env`:
   ```
   DB_CONNECTION=mysql
   DB_DATABASE=hotpay
   DB_USERNAME=...
   DB_PASSWORD=...
   ```
3. `php artisan migrate` lalu `php artisan db:seed`
   - Migrasi aman untuk database lama: tabel yang sudah ada tidak dibuat ulang, kolom yang kurang ditambahkan.
   - Seeder membuat 1 mesin (HP-BTM-001), 6 menu + slot, dan 1 akun operator.
     Isi dulu di `.env`: `OPERATOR_PHONE=082171577894` dan `OPERATOR_PASSWORD=...` (pilih sendiri),
     lalu jalankan seeder. Bila salah satunya kosong, akun operator dilewati dan operator tidak bisa login.
4. `php artisan storage:link` (agar foto menu yang diunggah operator tampil).

## 2. Fonnte (OTP WhatsApp)
```
FONNTE_TOKEN=token_dari_md.fonnte.com
```
Tanpa token, server lokal (`APP_ENV=local`) hanya menulis OTP ke log dan mengembalikan `debug_otp`.
Di production tanpa token, pengiriman OTP gagal (sengaja).

## 3. Midtrans Sandbox (QRIS)
```
MIDTRANS_SERVER_KEY=SB-Mid-server-...
MIDTRANS_CLIENT_KEY=SB-Mid-client-...
MIDTRANS_IS_PRODUCTION=false
```
- Webhook (Midtrans Dashboard → Settings → Payment → Notification URL):
  `https://DOMAIN-ANDA/api/midtrans/notification` (harus URL publik, mis. via ngrok).
- Saat server di localhost tanpa URL publik, status tetap terdeteksi: aplikasi memanggil
  `GET /api/transactions/{kode}/process-status` tiap 3 detik dan server menanyakan Midtrans langsung.
- Uji bayar: https://simulator.sandbox.midtrans.com/qris/index
- `POST /api/payments/simulate-success/{kode}` hanya hidup bila `APP_DEBUG=true` dan bukan production.

## 4. Mesin (ESP32/PLC)
`HARDWARE_API_KEY` wajib diisi di production; mesin mengirim header `X-Hardware-Key`.
Heartbeat: `POST /api/device/heartbeat/{machine_code}` dengan body opsional
`{"temperature_c": 85, "network_ms": 99}` → tampil di dashboard operator.

## 5. Aplikasi Flutter
Alamat server diatur lewat `ApiService.setBaseUrl(...)`. Emulator Android: `http://10.0.2.2:8000/api`.
HP fisik: IP laptop, mis. `http://192.168.1.10:8000/api` (jalankan `php artisan serve --host=0.0.0.0`).

## 6. Keamanan (sudah diterapkan)
- Rute operator memakai `auth:sanctum` + `role:operator`; password bawaan operator dihapus.
- Riwayat & profil hanya milik pengguna yang login.
- Webhook Midtrans wajib tanda tangan valid + nominal cocok; penyelesaian pembayaran idempoten dan terkunci.
- Register tidak bisa menimpa akun yang sudah terverifikasi; OTP hanya berlaku untuk aksinya.
- **Jangan commit `.env`.** Jika `.env` pernah terkirim ke pihak lain, putar (rotate) kunci Midtrans/Fonnte.

## 7. Status pemrosesan makanan (kenapa dulu macet di 95%)
Status proses hanya berubah bila mesin melapor ke `/api/device/process/{id}/status`. Tanpa mesin,
status tertahan di `heating` dan aplikasi menunggu terus. Sekarang:
- Bila mesin **tidak** mengirim heartbeat (default 120 detik) dan `HARDWARE_AUTO_PROGRESS=true`,
  server memajukan status sendiri: `heating` -> `ready_for_pickup` (setelah 60 dtk) -> `completed` (+30 dtk).
- Mesin yang aktif mengirim heartbeat selalu dikendalikan oleh mesin itu sendiri.
- Jalankan `php artisan schedule:work` agar pesanan tetap selesai walau aplikasi ditutup.
- Operator bisa memaksa: `POST /api/operator/orders/{kode}/process` body `{"action":"retry|ready|complete|fail"}`.

## 8. Endpoint tambahan
Customer: `POST /api/transactions/{kode}/cancel` (batalkan pesanan yang belum dibayar).
Operator: `GET /api/operator/orders`, `GET /api/operator/orders/{kode}`, `POST /api/operator/orders/{kode}/process`,
`GET /api/operator/stock-movements`, `POST /api/operator/product/{id}/toggle`,
`PUT /api/operator/profile`, `POST /api/operator/password`.

## 9. Status online / offline mesin
Satu sumber kebenaran: `Machine::connection()`.
- **LIVE**: mesin mengirim sinyal (heartbeat, polling `pending-command`, atau lapor status) dalam `HARDWARE_ALIVE_WINDOW_SEC` (120 dtk).
- **Simulasi**: tanpa mesin fisik, `MACHINE_SIMULATE_ONLINE=true` (bawaan di luar production) membuat mesin tampil ONLINE
  (API menandainya `is_simulated: true`). Di production selalu mati.
- **OFFLINE**: tidak ada sinyal dalam jendela waktu. Di production, checkout ditolak (`MACHINE_REQUIRE_ONLINE`).
- `php artisan schedule:work` menjalankan `hotpay:sync-machine-status` tiap menit untuk menyelaraskan kolom `status`.
- Mesin ESP32 disarankan mengirim `POST /api/device/heartbeat/{machine_code}` tiap 30 detik.
