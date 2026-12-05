import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/receipt/file_exporter.dart';
import '../../core/receipt/receipt_data.dart';
import '../../core/receipt/receipt_pdf.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/order_session.dart';
import '../../models/menu_item.dart';
import '../../models/order_model.dart';
import '../../widgets/app_image.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/hotpay_app_bar.dart';
import '../../widgets/hotpay_logo.dart';
import 'receipt_share_sheet.dart';

/// E-struk resmi. Datanya berasal dari transaksi di server:
///  - dari Riwayat   : [order] dikirim langsung (lalu disegarkan dari server);
///  - dari alur bayar: [OrderSession.order] (checkout / pembayaran yang baru selesai).
/// Struk bisa diunduh sebagai PDF atau gambar (PNG), dan dibagikan.
class ReceiptScreen extends StatefulWidget {
  final MenuItem? item;
  final OrderModel? order;

  const ReceiptScreen({super.key, this.item, this.order});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  final GlobalKey _captureKey = GlobalKey();
  OrderModel? _order;

  /// 'pdf' | 'png' | 'share' selama proses berjalan; null bila tidak ada.
  String? _busy;

  @override
  void initState() {
    super.initState();
    _order = widget.order ?? OrderSession.order;

    // Segarkan dari server agar metode, referensi, dan slot pasti terisi.
    final code = _order?.orderCode ?? OrderSession.orderCode;
    if (code.isNotEmpty) {
      ApiService.getOrder(code).then((fresh) {
        if (fresh != null && fresh.items.isNotEmpty && mounted) {
          setState(() => _order = fresh);
        }
      });
    }
  }

  ReceiptData get _data {
    final o = _order;
    if (o != null && o.items.isNotEmpty) return ReceiptData.fromOrder(o);
    return ReceiptData.fromItem(widget.item ?? OrderSession.firstItem ?? MenuItem.empty);
  }

  /// Tautan "Lihat Status Dispenser" hanya relevan bila makanan belum selesai diambil.
  bool get _showTrackLink {
    final o = _order;
    if (widget.order == null) return true; // alur bayar yang baru selesai
    return o != null && (o.status == OrderStatus.cooking || o.status == OrderStatus.ready);
  }

  // ---------------------------------------------------------------- aksi

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _outcomeMessage(SaveOutcome outcome, String kind) {
    switch (outcome) {
      case SaveOutcome.downloaded:
        return '$kind berhasil diunduh. Cek folder Unduhan.';
      case SaveOutcome.sharedSheet:
        return 'Pilih "Simpan ke Berkas" (atau Galeri/Drive) untuk menyimpan $kind.';
      case SaveOutcome.failed:
        return 'Gagal menyimpan $kind. Silakan coba lagi.';
    }
  }

  Future<void> _run(String key, Future<void> Function() job, String failMessage) async {
    if (_busy != null) return;
    setState(() => _busy = key);
    try {
      await job();
    } catch (e, st) {
      debugPrint('Receipt $key error: $e\n$st');
      _snack(failMessage);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _downloadPdf() => _run('pdf', () async {
        final d = _data;
        final bytes = await buildReceiptPdf(d);
        final out = await saveFile(
          bytes: bytes,
          fileName: '${d.fileBaseName}.pdf',
          mimeType: 'application/pdf',
        );
        _snack(_outcomeMessage(out, 'E-struk PDF'));
      }, 'Gagal membuat PDF e-struk. Silakan coba lagi.');

  Future<void> _downloadImage() => _run('png', () async {
        final d = _data;
        final bytes = await _capturePng();
        if (bytes == null) {
          _snack('Gagal membuat gambar e-struk. Silakan coba lagi.');
          return;
        }
        final out = await saveFile(
          bytes: bytes,
          fileName: '${d.fileBaseName}.png',
          mimeType: 'image/png',
        );
        _snack(_outcomeMessage(out, 'Gambar e-struk'));
      }, 'Gagal membuat gambar e-struk. Silakan coba lagi.');

  Future<bool> _open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Buka WhatsApp langsung dengan isi struk (pengguna tinggal memilih kontak tujuan).
  Future<void> _shareWhatsApp() async {
    final d = _data;
    final ok = await _open(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(d.whatsappText)}'));
    if (!ok) _snack('Tidak bisa membuka WhatsApp. Pastikan aplikasinya terpasang.');
  }

  /// Kirim e-struk ke email PILIHAN pelanggan lewat server (langsung masuk inbox, tanpa aplikasi email).
  Future<void> _shareEmail() => ReceiptShareSheet.show(
        context,
        data: _data,
        channel: ShareChannel.email,
      );

  Future<void> _share() => _run('share', () async {
        final d = _data;
        final bytes = await buildReceiptPdf(d);
        final ok = await shareFile(
          bytes: bytes,
          fileName: '${d.fileBaseName}.pdf',
          mimeType: 'application/pdf',
          text: d.shareText,
          subject: 'E-Struk HotPay ${d.orderLabel}',
        );
        if (!ok) _snack('Tidak bisa membuka menu bagikan di perangkat ini.');
      }, 'Gagal membagikan e-struk. Silakan coba lagi.');

  /// Foto kartu struk persis seperti yang tampil di layar (resolusi 3x agar tajam).
  Future<Uint8List?> _capturePng() async {
    final boundary = _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _snack('Nomor transaksi disalin!');
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final d = _data;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const HotPayAppBar(
        showBackButton: true,
        showProfile: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Column(
            children: [
              // Green Success Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.kioskBannerBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.kioskBannerBorder, width: 1.2),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(Icons.check_rounded, color: Colors.white, size: 22),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                d.isSimulation ? 'Simulasi Berhasil' : 'Transaksi Berhasil',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF047857),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.kioskBannerBorder,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  d.isSimulation ? 'SANDBOX' : 'LUNAS',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF047857),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            d.isSimulation
                                ? 'Pembayaran uji coba - ${d.modeNote}.'
                                : 'Sistem telah mengkonfirmasi pembayaran Anda via ${d.method}',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF065F46)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Struk resmi. RepaintBoundary = bagian yang difoto untuk "Simpan Gambar".
              RepaintBoundary(
                key: _captureKey,
                child: Container(
                  color: AppColors.background,
                  padding: const EdgeInsets.all(4),
                  child: _buildReceiptCard(d),
                ),
              ),
              const SizedBox(height: 20),

              // Tombol unduh / bagikan
              CustomButton(
                text: 'Unduh E-Struk Resmi (PDF)',
                isLoading: _busy == 'pdf',
                leadingIcon: const Icon(Icons.download_rounded, color: Colors.white, size: 18),
                onPressed: _busy == null ? _downloadPdf : null,
              ),
              const SizedBox(height: 12),
              CustomButton(
                type: ButtonType.outline,
                text: 'Simpan sebagai Gambar (PNG)',
                isLoading: _busy == 'png',
                leadingIcon: const Icon(Icons.image_outlined, size: 18, color: AppColors.textPrimary),
                onPressed: _busy == null ? _downloadImage : null,
              ),
              const SizedBox(height: 12),
              const SizedBox(height: 4),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Bagikan struk',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.black),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _shareTile(
                      icon: Icons.chat_rounded,
                      label: 'WhatsApp',
                      color: const Color(0xFF12B886),
                      onTap: _shareWhatsApp,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _shareTile(
                      icon: Icons.mail_outline_rounded,
                      label: 'Email',
                      color: const Color(0xFF4F6BED),
                      onTap: _shareEmail,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: _busy == null ? _share : null,
                icon: _busy == 'share'
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.attach_file_rounded, size: 16),
                label: const Text(
                  'Kirim sebagai berkas PDF lewat aplikasi lain',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 14),

              if (_showTrackLink)
                GestureDetector(
                  onTap: () {
                    Navigator.pushReplacementNamed(
                      context,
                      '/order-preparing',
                      arguments: widget.item ?? OrderSession.firstItem ?? MenuItem.empty,
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 16, color: AppColors.primary),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Lihat Status Dispenser & Pengambilan Makanan →',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _shareTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.45), width: 1.2),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReceiptCard(ReceiptData d) {
    final slotText = d.slot == '-' ? '' : ' | Dispenser ${d.slot}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border, width: 1),
        boxShadow: AppColors.softShadow,
      ),
      child: Column(
        children: [
          const HotPayLogo(iconSize: 22, fontSize: 17),
          const SizedBox(height: 6),
          const Text(
            'Vending Mesin Otomatis Makanan Hangat 24 Jam',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.black, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),

          Text(
            d.isSimulation ? 'TOTAL PEMBAYARAN SIMULASI' : 'TOTAL PEMBAYARAN BERHASIL',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Colors.black,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            d.totalText,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.black),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: d.isSimulation ? const Color(0xFFFFF7E6) : AppColors.infoLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  d.isSimulation ? Icons.science_outlined : Icons.verified_user_rounded,
                  size: 12,
                  color: d.isSimulation ? const Color(0xFFB45309) : AppColors.info,
                ),
                const SizedBox(width: 4),
                Text(
                  d.isSimulation ? 'STRUK SIMULASI - ${d.modeNote}' : 'Server Resmi Bank Indonesia (QRIS)',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: d.isSimulation ? const Color(0xFFB45309) : AppColors.info,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          _buildDashedLine(),
          const SizedBox(height: 14),

          _buildDetailRow('No. Transaksi', d.orderLabel, onCopy: () => _copy(d.orderCode.isEmpty ? d.orderLabel : d.orderCode)),
          const SizedBox(height: 8),
          _buildDetailRow('Waktu & Tanggal', d.time),
          const SizedBox(height: 8),
          _buildDetailRow(
            'Lokasi Kios',
            [
              d.slot == '-' ? d.kiosk : '${d.kiosk} (${d.slot})',
              if (d.location != '-') d.location,
            ].join('\n'),
          ),
          const SizedBox(height: 8),
          _buildDetailRow('Metode', d.method),
          const SizedBox(height: 8),
          _buildDetailRow('Ref. Pembayaran', d.reference),

          const SizedBox(height: 16),
          _buildDashedLine(),
          const SizedBox(height: 14),

          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'RINCIAN MENU SIAP SAJI',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.black,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(height: 12),

          for (final line in d.lines) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppImage(
                  assetPath: line.imageUrl,
                  placeholderLabel: line.name,
                  width: 52,
                  height: 52,
                  borderRadius: BorderRadius.circular(10),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              line.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Colors.black,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            CurrencyFormatter.format(line.total),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Kuantitas: ${line.quantity} porsi',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Suhu Baki Hangat ${d.temperature}$slotText',
                        style: const TextStyle(fontSize: 10, color: Colors.black),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],

          if (d.portion.isNotEmpty) ...[
            _buildSpecSubRow('Porsi: ${d.portion}', 'Standar'),
            const SizedBox(height: 4),
          ],
          _buildSpecSubRow('Suhu Siap Hangat: ${d.temperature} Dispenser', 'Optimal'),
          const SizedBox(height: 4),
          _buildSpecSubRow('Waktu Siap Otomatis: < 3 Menit', 'Otomatis'),

          const SizedBox(height: 14),
          _buildDashedLine(),
          const SizedBox(height: 12),

          _buildPriceRow('Subtotal ${d.totalPortions} Porsi', d.totalText),
          const SizedBox(height: 6),
          _buildPriceRow('Biaya Layanan Kios Otomatis', 'GRATIS', valueColor: AppColors.success),
          const SizedBox(height: 6),
          _buildPriceRow('Pajak Restoran (PB1 10%)', 'Sudah Termasuk'),
          const SizedBox(height: 10),
          const Divider(),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total Bersih',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.black),
              ),
              Text(
                d.totalText,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String title, String val, {VoidCallback? onCopy}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.black),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: Text(
                  val,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                ),
              ),
              if (onCopy != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  onTap: onCopy,
                  child: const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.copy_rounded, size: 13, color: Colors.black54),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSpecSubRow(String text, String badge) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            '• $text',
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Colors.black),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          badge,
          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.black),
        ),
      ],
    );
  }

  Widget _buildPriceRow(String title, String val, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.black),
        ),
        Text(
          val,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: valueColor ?? Colors.black,
          ),
        ),
      ],
    );
  }

  Widget _buildDashedLine() {
    return Row(
      children: List.generate(
        35,
        (index) => Expanded(
          child: Container(
            color: index % 2 == 0 ? Colors.transparent : AppColors.border,
            height: 1.5,
          ),
        ),
      ),
    );
  }
}
