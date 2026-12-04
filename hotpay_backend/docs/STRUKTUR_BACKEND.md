# Struktur Backend HotPay

Backend dipisah per pengguna: **customer**, **operator**, **perangkat IoT**, dan **webhook**.
Alamat (URL) semua endpoint **tidak berubah**, jadi aplikasi Flutter tetap kompatibel.

## Peta folder

```
routes/
  api.php                 pemuat saja (require file di bawah)
  api/shared.php          tanpa login: health, katalog menu, info mesin, carousel
  api/customer.php        auth + OTP, profil, checkout, riwayat, status pesanan
  api/operator.php        login operator, dashboard, stok, menu, laporan
  api/webhook.php         callback Midtrans
  api/device.php          ESP32 / PLC (header X-Hardware-Key)

app/Http/Controllers/Api/
  Shared/                 ProductController, MachineController, SplashController
  Customer/               AuthController, GoogleAuthController, ProfileController,
                          OrderController, PaymentSimulationController
  Operator/               AuthController, DashboardController, InventoryController,
                          MenuController, RevenueController
  Webhook/                MidtransController
  Device/                 DeviceController

app/Services/
  Customer/CheckoutService     reservasi stok + pembuatan QRIS
  Operator/StockService        restok slot
  Operator/MenuService         tambah / ubah menu
  Payment/ Hardware/ Whatsapp/ Auth/ Reports/   (layanan bersama, tidak berubah)

app/Support/
  ApiResponse, PhoneNumber (normalisasi nomor HP, dipakai customer & operator)
app/Exceptions/ApiException    gagal aturan bisnis -> respons JSON standar
```

## Aturan akses

| Kelompok | Middleware | Catatan |
|---|---|---|
| Shared, Webhook | tidak ada | webhook dijaga `signature_key` + cek nominal |
| Customer (auth) | `throttle:otp` / `throttle:login` | register, OTP, login, Google, reset sandi |
| Customer (lainnya) | `auth:sanctum` + `role:customer` | token operator ditolak 403 |
| Operator | `auth:sanctum` + `role:operator` | token customer ditolak 403 |
| Device | `hardware` | header `X-Hardware-Key` |

## Konvensi

- Controller hanya: validasi input, panggil service, bentuk respons.
- Aturan bisnis yang gagal: `throw new ApiException($pesan, $status)`. Bila dilempar di dalam
  `DB::transaction()`, seluruh perubahan otomatis di-rollback.
- Mencari user lewat nomor HP: `User::customers()->withPhone($nomor)` / `User::operators()->withPhone($nomor)`.
- Menambah endpoint: pilih file route sesuai pengguna, taruh controller di folder yang sama.
