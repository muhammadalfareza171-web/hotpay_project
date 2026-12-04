<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>E-Struk HotPay</title>
</head>
<body style="margin:0;padding:0;background:#F5F7FB;font-family:Arial,Helvetica,sans-serif;color:#1F2937;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F5F7FB;padding:24px 12px;">
  <tr><td align="center">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;background:#ffffff;border-radius:16px;overflow:hidden;">
      <tr><td style="background:#F97316;padding:22px 24px;color:#ffffff;">
        <div style="font-size:20px;font-weight:800;">HotPay</div>
        <div style="font-size:12px;opacity:.9;">Hot Food Vending Mesin</div>
      </td></tr>
      <tr><td style="padding:24px;">
        <div style="font-size:18px;font-weight:800;">Pembayaran berhasil 🎉</div>
        <div style="font-size:13px;color:#6B7280;margin-top:4px;">Terima kasih telah menikmati sajian hangat HotPay. Berikut e-struk pesanan Anda.</div>

        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin-top:18px;font-size:13px;">
          <tr><td style="color:#6B7280;padding:4px 0;">No. Pesanan</td><td align="right" style="font-weight:700;">{{ $label }}</td></tr>
          <tr><td style="color:#6B7280;padding:4px 0;">Kode Transaksi</td><td align="right" style="font-weight:700;">{{ $trx->order_code }}</td></tr>
          <tr><td style="color:#6B7280;padding:4px 0;">Waktu</td><td align="right">{{ $time }}</td></tr>
          @if($machine)
          <tr><td style="color:#6B7280;padding:4px 0;">Mesin</td><td align="right">{{ $machine->machine_name }}@if($machine->location) — {{ $machine->location }}@endif</td></tr>
          @endif
          <tr><td style="color:#6B7280;padding:4px 0;">Metode Bayar</td><td align="right">{{ $method }}</td></tr>
        </table>

        <div style="border-top:1px dashed #D1D5DB;margin:16px 0;"></div>

        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="font-size:13px;">
          @foreach($items as $item)
          <tr>
            <td style="padding:6px 0;">{{ $item->product?->product_name ?? 'Menu HotPay' }}<br><span style="color:#6B7280;font-size:12px;">{{ $item->quantity }} × Rp {{ number_format((float) $item->unit_price, 0, ',', '.') }}</span></td>
            <td align="right" style="font-weight:700;vertical-align:top;padding:6px 0;">Rp {{ number_format((float) $item->subtotal, 0, ',', '.') }}</td>
          </tr>
          @endforeach
        </table>

        <div style="border-top:1px dashed #D1D5DB;margin:16px 0;"></div>

        <table role="presentation" width="100%" cellpadding="0" cellspacing="0">
          <tr>
            <td style="font-size:14px;font-weight:800;">Total</td>
            <td align="right" style="font-size:18px;font-weight:800;color:#F97316;">{{ $total }}</td>
          </tr>
        </table>

        <div style="font-size:11px;color:#9CA3AF;margin-top:22px;text-align:center;">Email ini dikirim otomatis oleh HotPay. Simpan sebagai bukti transaksi Anda.</div>
      </td></tr>
    </table>
  </td></tr>
</table>
</body>
</html>
