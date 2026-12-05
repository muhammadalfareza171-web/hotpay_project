import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../utils/currency_formatter.dart';
import 'receipt_data.dart';

const PdfColor _orange = PdfColor.fromInt(0xFFFF5C00);
const PdfColor _ink = PdfColor.fromInt(0xFF1E1B3A);
const PdfColor _muted = PdfColor.fromInt(0xFF6B7280);
const PdfColor _line = PdfColor.fromInt(0xFFD1D5DB);
const PdfColor _green = PdfColor.fromInt(0xFF047857);
const PdfColor _greenBg = PdfColor.fromInt(0xFFD1FAE5);

/// Font bawaan PDF (Helvetica) hanya mengenal karakter Latin-1. Karakter lain
/// (emoji, tanda kutip melengkung, dll.) diganti agar tidak muncul kotak kosong.
String _safe(String v) {
  final out = StringBuffer();
  for (final r in v.runes) {
    if (r == 0x2022) {
      out.write('-'); // bullet
    } else if (r == 0x2013 || r == 0x2014) {
      out.write('-');
    } else if (r == 0x2018 || r == 0x2019) {
      out.write("'");
    } else if (r == 0x201C || r == 0x201D) {
      out.write('"');
    } else if (r < 0x20 && r != 0x0A) {
      continue;
    } else if (r > 0xFF || (r >= 0x80 && r <= 0x9F)) {
      out.write('?');
    } else {
      out.writeCharCode(r);
    }
  }
  return out.toString();
}

/// Membuat e-struk resmi dalam bentuk PDF (A5). Teks tetap bisa dipilih/disalin.
Future<Uint8List> buildReceiptPdf(ReceiptData d) async {
  final doc = pw.Document(
    title: 'E-Struk HotPay ${_safe(d.orderLabel)}',
    author: 'HotPay',
    creator: 'HotPay',
    subject: 'Bukti pembayaran pesanan ${_safe(d.orderCode)}',
  );

  pw.Widget dash() => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 8),
        child: pw.Divider(
          height: 1,
          thickness: 0.8,
          color: _line,
          borderStyle: pw.BorderStyle.dashed,
        ),
      );

  pw.Widget row(String label, String value, {bool bold = false, PdfColor? color, double size = 9.5}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 92,
            child: pw.Text(_safe(label), style: pw.TextStyle(fontSize: size, color: _muted)),
          ),
          pw.Expanded(
            child: pw.Text(
              _safe(value),
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(
                fontSize: size,
                color: color ?? _ink,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (context) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Header merek
            pw.Center(
              child: pw.Column(
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: pw.BoxDecoration(
                      color: _orange,
                      borderRadius: pw.BorderRadius.circular(8),
                    ),
                    child: pw.Text(
                      'HotPay',
                      style: pw.TextStyle(
                        fontSize: 18,
                        color: PdfColors.white,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                  pw.SizedBox(height: 5),
                  pw.Text(
                    'Vending Mesin Otomatis Makanan Hangat 24 Jam',
                    style: pw.TextStyle(fontSize: 8.5, color: _muted),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 14),

            // Total
            pw.Center(
              child: pw.Text(
                d.isSimulation ? 'TOTAL PEMBAYARAN SIMULASI' : 'TOTAL PEMBAYARAN BERHASIL',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  color: _muted,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Center(
              child: pw.Text(
                d.totalText,
                style: pw.TextStyle(fontSize: 24, color: _ink, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Center(
              child: pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: pw.BoxDecoration(
                  color: _greenBg,
                  borderRadius: pw.BorderRadius.circular(10),
                ),
                child: pw.Text(
                  d.isSimulation
                      ? 'STRUK SIMULASI - ${_safe(d.modeNote)}'
                      : 'LUNAS via ${_safe(d.method)}',
                  style: pw.TextStyle(fontSize: 8.5, color: _green, fontWeight: pw.FontWeight.bold),
                ),
              ),
            ),
            dash(),

            // Detail transaksi
            row('No. Transaksi', d.orderLabel, bold: true),
            row('Kode Pesanan', d.orderCode, size: 8.5),
            row('Waktu & Tanggal', d.time),
            row('Lokasi Kios', d.kiosk),
            if (d.location != '-') row('', d.location, size: 8.5),
            row('Dispenser', d.slot),
            row('Metode', d.method),
            row('Ref. Pembayaran', d.reference, size: 8),
            row('Status', d.statusLabel, bold: true),
            dash(),

            // Rincian menu
            pw.Text(
              'RINCIAN MENU SIAP SAJI',
              style: pw.TextStyle(fontSize: 9, color: _muted, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            ...d.lines.map(
              (l) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 5),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            _safe(l.name),
                            style: pw.TextStyle(
                              fontSize: 10.5,
                              color: _ink,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.SizedBox(height: 1),
                          pw.Text(
                            '${l.quantity} porsi x ${CurrencyFormatter.format(l.unitPrice)}',
                            style: pw.TextStyle(fontSize: 8.5, color: _muted),
                          ),
                        ],
                      ),
                    ),
                    pw.Text(
                      CurrencyFormatter.format(l.total),
                      style: pw.TextStyle(
                        fontSize: 10.5,
                        color: _ink,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (d.portion.isNotEmpty) row('Porsi', d.portion, size: 8.5),
            row('Suhu Siap Saji', _safe(d.temperature), size: 8.5),
            row('Waktu Siap', 'Otomatis, < 3 menit', size: 8.5),
            dash(),

            // Rincian biaya
            row('Subtotal ${d.totalPortions} porsi', d.totalText),
            row('Biaya Layanan Kios', 'GRATIS', color: _green),
            row('Pajak Restoran (PB1 10%)', 'Sudah termasuk'),
            pw.SizedBox(height: 4),
            pw.Divider(height: 1, thickness: 1, color: _ink),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Total Bersih',
                  style: pw.TextStyle(fontSize: 12, color: _ink, fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  d.totalText,
                  style: pw.TextStyle(fontSize: 15, color: _orange, fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),

            pw.Spacer(),
            pw.Center(
              child: pw.Text(
                'Terima kasih telah memesan di HotPay. Simpan struk ini sebagai bukti pembayaran.',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 8, color: _muted),
              ),
            ),
          ],
        );
      },
    ),
  );

  return doc.save();
}
