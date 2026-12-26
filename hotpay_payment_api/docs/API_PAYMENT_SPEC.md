# Spesifikasi API Pembayaran HotPay

Base URL lokal (default): `http://127.0.0.1:8001/api`  
Format respons standar:
```json
{
  "status": "success",
  "message": "...",
  "data": {}
}
```

## Autentikasi

| Akses | Header | Keterangan |
|---|---|---|
| Publik | - | Health check & webhook Midtrans |
| Customer / Guest | `Authorization: Bearer <token>` **atau** `X-Guest-Token: <guest_token>` | Token operator ditolak (`403`) |
| Customer only | `Authorization: Bearer <customer_token>` | Tamu ditolak (`401`), operator ditolak (`403`) |
| Operator only | `Authorization: Bearer <operator_token>` | Customer ditolak (`403`) |

---

## 1. Health Check

### `GET /api/health`
Auth: Publik

Respons `200`:
```json
{
  "service": "HotPay Payment API",
  "status": "healthy",
  "payment_environment": "sandbox",
  "midtrans_configured": true,
  "timestamp": "2026-12-26T21:30:00+07:00"
}
```

---

## 2. Checkout & Transaksi (Customer / Guest)

### `POST /api/transactions/validate`
Validasi mesin, produk aktif, harga dari DB, dan stok tersedia sebelum membuat tagihan.

Request:
```json
{
  "machine_code": "HP-001",
  "items": [
    { "product_id": 1, "quantity": 2 }
  ]
}
```

### `POST /api/transactions`
Membuat transaksi `pending`, mencadangkan stok, dan membuat QRIS dinamis via Midtrans.

Request:
```json
{
  "machine_code": "HP-001",
  "items": [
    { "product_id": 1, "quantity": 1 }
  ]
}
```

Respons `201` (menyertakan `guest_token` bila tanpa login):
```json
{
  "status": "success",
  "message": "Checkout berhasil. Silakan scan kode QRIS untuk membayar.",
  "data": {
    "order_code": "TRX-20261226-ABC123",
    "total_amount": 18000,
    "is_guest": true,
    "guest_token": "random40chars...",
    "payment": {
      "gateway": "Midtrans",
      "method": "QRIS",
      "qr_string": "00020101...",
      "qr_code_url": "https://api.sandbox.midtrans.com/v4/qris/.../qr-code",
      "expires_at": "2026-12-26T21:45:00+07:00",
      "expires_in_seconds": 900,
      "environment": "sandbox",
      "is_simulated": false
    }
  }
}
```

### `GET /api/transactions/{orderCode}`
Ambil detail transaksi beserta item, mesin, pembayaran, dan status proses.

### `GET /api/transactions/{orderCode}/process-status`
Polling status pembayaran + proses mesin (otomatis query status Midtrans maks 1x/4 detik bila masih `pending`).

### `POST /api/transactions/{orderCode}/cancel`
Membatalkan pesanan `pending` di Midtrans dan database.

### `POST /api/transactions/{orderCode}/acknowledge`
Menutup pesanan `ready_for_pickup` menjadi `completed`.

### `POST /api/transactions/{orderCode}/email-receipt`
Mengirim e-struk HTML via SMTP (rate limit `6/menit` per IP & `5/jam` per order).

Request:
```json
{
  "email": "pembeli@email.com"
}
```

---

## 3. Pembayaran Khusus (Customer / Guest)

### `GET /api/payments/{orderCode}`
Detail khusus pembayaran (`payment_id`, `gateway_name`, `gateway_reference`, `payment_method`, `environment`, `is_simulated`, `amount`, `payment_status`, `transaction_status`, `qris_payload`, `expires_at`, `paid_at`).

### `POST /api/payments/{orderCode}/sync`
Sinkronisasi status pembayaran langsung ke Midtrans API (dibatasi cache lock 4 detik). Menandai `paid` (beserta pengurangan stok & trigger hardware/WA), `cancelled`, atau `expired` sesuai respons gateway.

### `POST /api/payments/snap`
Membuat Midtrans Snap Token & redirect URL untuk pesanan `pending` yang sudah dibuat.

Request:
```json
{
  "order_code": "TRX-20261226-ABC123"
}
```

Respons `200`:
```json
{
  "status": "success",
  "message": "Token pembayaran Snap berhasil dibuat.",
  "data": {
    "order_code": "TRX-20261226-ABC123",
    "amount": 18000,
    "snap_token": "...",
    "redirect_url": "https://app.sandbox.midtrans.com/snap/v2/vtweb/...",
    "environment": "sandbox",
    "is_simulated": false
  }
}
```

### `POST /api/payments/simulate-success/{orderCode}`
Pelunasan simulasi lokal **khusus non-production & QR mock**. QR sandbox/production ditolak dengan `409`.

---

## 4. Riwayat Pelanggan (Customer Auth)

### `GET /api/orders/history?filter=Semua&q=`
Nilai `filter`: `Semua` | `Diproses` | `Selesai`. Hanya menampilkan pesanan yang sudah dibayar (`paid`, `processing`, `completed`).

### `GET /api/orders/active`
Mengembalikan pesanan `paid` / `processing` terbaru milik customer (atau `null` jika tidak ada).

---

## 5. Webhook Midtrans (Publik + Signature SHA-512)

### `POST /api/payments/callback`
### `POST /api/midtrans/notification`

Rumus signature:
```text
SHA512(order_id + status_code + gross_amount + secret)
```
`secret` dicek terhadap `MIDTRANS_{MODE}_SIGNATURE_KEY` lalu fallback ke `MIDTRANS_{MODE}_SERVER_KEY`.

Validasi:
- Payload tidak lengkap -> `400`
- Signature tidak valid -> `403` (dicatat `rejected` di `payment_callbacks`)
- Order tidak ditemukan -> `404`
- `gross_amount` tidak cocok dengan `total_amount` -> `422` (dicatat `amount_mismatch` untuk operator)
- `capture`/`settlement` (non-challenge) -> `settle()` idempoten -> `200`
- `deny`/`cancel` -> `cancelled` -> `200`
- `expire` -> `expired` -> `200`
- Dana masuk pada order `cancelled`/`failed` -> tidak dihidupkan kembali, dicatat sebagai `PAYMENT_NEEDS_REFUND` di `audit_logs`

---

## 6. Monitoring Pembayaran Operator (Operator Auth)

### `GET /api/operator/payments`
Query opsional: `status`, `environment`, `method`, `q`, `from`, `to`, `per_page`.  
Mengembalikan `summary` (`total_count`, `paid_count`, `pending_count`, `paid_amount`), `items`, dan `pagination`.

### `GET /api/operator/payments/{orderCode}`
Detail lengkap pembayaran termasuk data customer, mesin, item, seluruh `callbacks`, dan `audit_logs`.

### `GET /api/payments/{orderCode}/callbacks`
Riwayat seluruh webhook callback yang pernah diterima untuk suatu `orderCode`.

### `GET /api/operator/payments/issues`
Daftar pembayaran bermasalah yang butuh tindakan operator (`needs_refund` dan `amount_mismatch`).
