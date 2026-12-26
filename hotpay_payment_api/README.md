# HotPay Payment API

Folder API pembayaran **terpisah & mandiri** yang diekstrak dari `hotpay_backend` (`c:\laragon\www\hotpay_project`).  
Seluruh URL endpoint pembayaran **kompatibel 100%** dengan aplikasi Flutter `hotpay_app` dan webhook Midtrans, serta dilengkapi endpoint tambahan khusus pembayaran (Snap, detail/sync pembayaran, monitoring operator, dan pelaporan isu refund).

## Fitur Lengkap

- **Checkout & Validasi Order** (`POST /api/transactions/validate`, `POST /api/transactions`) — harga selalu diambil dari database, reservasi & kunci stok (`lockForUpdate`), dukungan **pelanggan login (Sanctum)** dan **tamu (`X-Guest-Token`)**.
- **Midtrans Core API QRIS** — auto-deteksi environment `mock` / `sandbox` / `production` dari prefix Server Key (`SB-` = sandbox), preferensi gambar `generate-qr-code-v2`.
- **Midtrans Snap Token** (`POST /api/payments/snap`) — pembuatan Snap token & redirect URL untuk pesanan `pending`.
- **Cek & Sinkronisasi Status Pembayaran** (`GET /api/payments/{orderCode}`, `POST /api/payments/{orderCode}/sync`, `GET /api/transactions/{orderCode}/process-status`) — dengan cache lock 4 detik per order dan auto-expire transaksi overdue.
- **Webhook Midtrans** (`POST /api/payments/callback`, `POST /api/midtrans/notification`) — verifikasi tanda tangan SHA-512 (`MIDTRANS_*_SIGNATURE_KEY` atau fallback `SERVER_KEY`), validasi nominal `gross_amount`, pencatatan semua callback ke tabel `payment_callbacks`, dan idempotent settlement.
- **Pembatalan Transaksi** (`POST /api/transactions/{orderCode}/cancel`) — membatalkan transaksi di Midtrans sekaligus di database.
- **E-Struk Email & WhatsApp** (`POST /api/transactions/{orderCode}/email-receipt`, plus trigger otomatis WhatsApp Fonnte & trigger mesin IoT pasca-lunas).
- **Simulasi Pembayaran Lokal** (`POST /api/payments/simulate-success/{orderCode}`) — hanya aktif di non-production untuk QR `mock` (QR sandbox/production ditolak 409).
- **Monitoring Operator** (`GET /api/operator/payments`, `GET /api/operator/payments/{orderCode}`, `GET /api/payments/{orderCode}/callbacks`, `GET /api/operator/payments/issues`).
- **Riwayat & Pesanan Aktif Pelanggan** (`GET /api/orders/history`, `GET /api/orders/active`).
- **Isu Refund Otomatis** — jika dana masuk untuk order yang sudah `cancelled`/`failed`, sistem tidak menghidupkan kembali order tersebut dan mencatat `PAYMENT_NEEDS_REFUND` di `audit_logs` agar muncul di `/api/operator/payments/issues`.

## Cara Menjalankan

### Cara 1: Dengan Docker (1 Klik, Tanpa Install PHP/Composer/Laragon)

1. Pastikan **Docker Desktop** sudah terbuka dan berstatus **Engine running**.
2. Di Windows, **klik 2x [`start-windows.bat`](start-windows.bat)**:
   - Otomatis membuat `.env` dari `.env.docker.example` dan mengisi `APP_KEY` baru.
   - Membangun container **Nginx + PHP 8.3-FPM + Scheduler (auto-expire) + MySQL 8**.
   - Menjalankan `php artisan migrate --force` dan `db:seed` (data demo idempoten jika `AUTO_SEED=true`).
3. Cek di browser: `http://localhost:8001/api/health`
4. Untuk mematikan container: **klik 2x [`stop-windows.bat`](stop-windows.bat)**.

Atau manual via terminal (Mac / Linux / Windows):
```bash
cd c:\laragon\www\hotpay_project\hotpay_payment_api
copy .env.docker.example .env
# isi APP_KEY (mis. php artisan key:generate atau string base64 32-byte)
docker compose build app
docker compose up -d --no-build
```

**Koneksi Database Docker:**
- **Bawaan (standalone):** MySQL 8 di dalam container — akses dari DBeaver/HeidiSQL di `127.0.0.1:3307`, database `hotpay_payment`, user `hotpay`, pass `hotpay_pass` (port `3307` agar tidak bentrok dengan Laragon `3306`).
- **Sambung ke MySQL Laragon di laptop (opsional):** ubah bagian database di `.env` menjadi:
  ```env
  DB_HOST=host.docker.internal
  DB_PORT=3306
  DB_DATABASE=hotpay
  DB_USERNAME=root
  DB_PASSWORD=
  AUTO_SEED=false
  ```

### Cara 2: Lokal Tanpa Docker (Laragon / PHP)

```bash
cd c:\laragon\www\hotpay_project\hotpay_payment_api

# 1. Install dependencies (PHP ^8.3, Laravel 13, Sanctum 4)
composer install

# 2. Salin konfigurasi environment
copy .env.example .env
php artisan key:generate

# 3. Sesuaikan koneksi database & Midtrans di .env
#    (Gunakan DB `hotpay` yang sama dengan hotpay_backend agar token Sanctum & data terhubung langsung)

# 4. Jalankan migrasi (aman untuk database yang sudah ada)
php artisan migrate

# 5. (Opsional jika DB kosong/standalone) Seed data demo
php artisan db:seed

# 6. Jalankan server API pembayaran (default port 8001 agar tidak bentrok dengan hotpay_backend:8000)
php artisan serve --host=0.0.0.0 --port=8001
```

## Menjalankan Automated Test

```bash
php artisan test
```

Suite test meliputi:
- `tests/Unit/ApiResponseFormatTest.php`
- `tests/Unit/CheckoutServiceTest.php`
- `tests/Unit/MidtransSignatureTest.php`
- `tests/Unit/PaymentReferenceTest.php`
- `tests/Feature/CheckoutValidationApiTest.php`
- `tests/Feature/MidtransQrisTest.php`
- `tests/Feature/PaymentWebhookTest.php`
- `tests/Feature/PaymentApiEndpointsTest.php`

## Mode Midtrans

| Mode | Kondisi | Keterangan |
|---|---|---|
| `mock` | Server Key kosong / placeholder | QR simulasi lokal, dapat dilunasi via `/api/payments/simulate-success/{orderCode}` (non-production) |
| `sandbox` | Server Key diawali `SB-` | QR asli Midtrans Sandbox, bayar via [Midtrans QRIS Simulator v2](https://simulator.sandbox.midtrans.com/v2/qris/index) |
| `production` | Server Key production | Transaksi uang nyata, simulasi dinonaktifkan |

## Webhook Midtrans

Arahkan Payment Notification URL di Dashboard Midtrans ke salah satu:
- `POST https://DOMAIN-ANDA/api/midtrans/notification`
- `POST https://DOMAIN-ANDA/api/payments/callback`

## Dokumentasi & Postman

- Spesifikasi endpoint lengkap: [`docs/API_PAYMENT_SPEC.md`](docs/API_PAYMENT_SPEC.md)
- Koleksi Postman: [`postman/HotPay_Payment_API.postman_collection.json`](postman/HotPay_Payment_API.postman_collection.json)

## Struktur Folder

```text
hotpay_payment_api/
├── app/
│   ├── Exceptions/ApiException.php
│   ├── Http/
│   │   ├── Controllers/Api/
│   │   │   ├── HealthController.php
│   │   │   ├── Customer/
│   │   │   │   ├── OrderController.php
│   │   │   │   ├── PaymentController.php
│   │   │   │   └── PaymentSimulationController.php
│   │   │   ├── Operator/
│   │   │   │   ├── PaymentIssueController.php
│   │   │   │   └── PaymentMonitorController.php
│   │   │   └── Webhook/
│   │   │       └── MidtransController.php
│   │   ├── Middleware/
│   │   │   ├── CustomerOrGuestMiddleware.php
│   │   │   └── RoleMiddleware.php
│   │   └── Resources/
│   │       ├── OrderResource.php
│   │       └── PublicUrl.php
│   ├── Mail/ReceiptMail.php
│   ├── Models/ (Payment, PaymentCallback, Transaction, TransactionItem, AuditLog, Machine, MachineSlot, MachineProcess, Product, StockMovement, Notification, Otp, User)
│   ├── Providers/AppServiceProvider.php
│   ├── Services/
│   │   ├── Customer/CheckoutService.php
│   │   ├── Hardware/ (HardwareTriggerService, ProcessProgressService)
│   │   ├── Operator/NotificationService.php
│   │   ├── Payment/ (MidtransService, PaymentSettlementService)
│   │   └── Whatsapp/FonnteService.php
│   └── Support/ (ApiResponse, PhoneNumber)
├── bootstrap/ (app.php, providers.php)
├── config/ (app, auth, cache, cors, database, filesystems, fonnte, hardware, logging, mail, midtrans, operator, queue, sanctum, services, session)
├── database/ (factories, migrations, seeders)
├── docker/
│   ├── Dockerfile
│   ├── entrypoint.sh
│   └── nginx.conf
├── docs/API_PAYMENT_SPEC.md
├── postman/HotPay_Payment_API.postman_collection.json
├── resources/views/emails/receipt.blade.php
├── routes/
│   ├── api.php
│   ├── api/ (customer.php, operator.php, webhook.php)
│   ├── console.php
│   └── web.php
├── tests/ (Feature, Unit)
├── .dockerignore
├── .env.docker.example
├── docker-compose.yml
├── start-windows.bat
└── stop-windows.bat
```
