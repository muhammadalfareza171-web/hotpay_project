import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/hotpay_bottom_nav.dart';
import '../../core/services/api_service.dart';
import '../../core/utils/active_order.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/order_session.dart';
import '../../models/menu_item.dart';
import '../../models/order_model.dart';
import '../../widgets/hotpay_app_bar.dart';
import '../../widgets/custom_button.dart';
import 'payment_success_dialog.dart';

class QrisPaymentScreen extends StatefulWidget {
  final MenuItem? item;

  const QrisPaymentScreen({super.key, this.item});

  @override
  State<QrisPaymentScreen> createState() => _QrisPaymentScreenState();
}

class _QrisPaymentScreenState extends State<QrisPaymentScreen> {
  MenuItem get _item => widget.item!;

  Timer? _countdown;
  Timer? _poller;
  int _secondsRemaining = 0;
  bool _creating = true;
  bool _handled = false;
  bool _polling = false;
  String? _error;
  String? _qrCodeUrl;
  String? _qrString;
  bool _isSimulated = false; // true hanya untuk QR mock (tanpa kunci Midtrans)
  String _environment = 'mock'; // mock | sandbox | production

  String get _orderCode => OrderSession.orderLabel;

  @override
  void initState() {
    super.initState();
    if (widget.item == null) {
      _creating = false;
      _error = 'Menu tidak ditemukan. Silakan pilih menu lagi.';
    } else {
      _createOrder();
    }
  }

  /// Buat pesanan di server: harga & stok dicek server, QRIS dibuat lewat Midtrans.
  Future<void> _createOrder() async {
    setState(() {
      _creating = true;
      _error = null;
      _handled = false;
    });

    final res = await ApiService.checkout(
      productId: int.tryParse(_item.id) ?? 0,
      quantity: OrderSession.quantity,
    );
    if (!mounted) return;

    if (res['success'] != true || res['data'] is! Map) {
      setState(() {
        _creating = false;
        _error = res['message']?.toString() ?? 'Gagal membuat pesanan.';
      });
      return;
    }

    final data = Map<String, dynamic>.from(res['data'] as Map);
    final payment = data['payment'] is Map ? Map<String, dynamic>.from(data['payment'] as Map) : <String, dynamic>{};

    OrderSession.orderCode = data['order_code']?.toString() ?? '';
    if (data['order'] is Map) {
      OrderSession.order = OrderModel.fromJson(Map<String, dynamic>.from(data['order'] as Map));
    }

    setState(() {
      _creating = false;
      _qrCodeUrl = payment['qr_code_url']?.toString();
      _qrString = payment['qr_string']?.toString();
      _isSimulated = payment['is_simulated'] == true;
      _environment = payment['environment']?.toString() ?? 'production';
      _secondsRemaining =
          (payment['expires_in_seconds'] is num) ? (payment['expires_in_seconds'] as num).toInt() : 900;
    });
    _startCountdown();
    _startPolling();
  }

  void _startCountdown() {
    _countdown?.cancel();
    _countdown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        t.cancel();
        _poll(); // biarkan server yang menentukan: kedaluwarsa atau terlanjur dibayar
      }
    });
  }

  void _startPolling() {
    _poller?.cancel();
    _poller = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  void _stopTimers() {
    _countdown?.cancel();
    _poller?.cancel();
  }

  /// Status asli dari server (Midtrans webhook / pengecekan status).
  Future<void> _poll() async {
    if (_handled || _polling || OrderSession.orderCode.isEmpty) return;
    _polling = true;
    try {
      final st = await ApiService.getProcessStatus(OrderSession.orderCode);
      if (!mounted || _handled || st.isEmpty) return;

      final trx = st['transaction_status']?.toString();
      if (trx == 'paid' || trx == 'processing' || trx == 'completed') {
        _handled = true;
        _stopTimers();
        await _onPaymentSuccess();
      } else if (trx == 'expired' || trx == 'cancelled' || trx == 'failed') {
        _handled = true;
        _stopTimers();
        setState(() {
          _error = trx == 'expired'
              ? 'Waktu pembayaran habis. Silakan pesan ulang.'
              : 'Pembayaran dibatalkan atau gagal. Silakan pesan ulang.';
        });
      }
    } finally {
      _polling = false;
    }
  }

  /// Hanya muncul untuk QR mock (tanpa kunci Midtrans). Sandbox dibayar lewat Midtrans Simulator.
  Future<void> _simulate() async {
    final r = await ApiService.simulatePayment(OrderSession.orderCode);
    if (!mounted) return;
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.message)));
      return;
    }
    _poll();
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }

  String get _formattedTimer {
    final minutes = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _onPaymentSuccess() async {
    final fresh = await ApiService.getOrder(OrderSession.orderCode);
    if (fresh != null) OrderSession.order = fresh;
    if (!mounted) return;
    ActiveOrder.start(_item); // pesanan mulai dimasak
    PaymentSuccessDialog.show(context, item: _item, orderId: OrderSession.orderLabel);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const HotPayAppBar(
        showBackButton: true,
        showProfile: true,
      ),
      bottomNavigationBar: const HotPayBottomNav(currentIndex: 1),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Order Number & Total Tagihan Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSecondary,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'No. Pesanan:',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              _orderCode,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                await Clipboard.setData(ClipboardData(text: _orderCode));
                                messenger.showSnackBar(
                                  const SnackBar(content: Text('Nomor pesanan disalin!')),
                                );
                              },
                              child: const Icon(
                                Icons.copy_rounded,
                                size: 14,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'Total Tagihan',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          CurrencyFormatter.format(widget.item == null ? 0 : OrderSession.totalFor(_item)),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // QRIS Payment Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border, width: 1.2),
                  boxShadow: AppColors.softShadow,
                ),
                child: Column(
                  children: [
                    // Header: QRIS & GPN Logo
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'QRIS',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                color: AppColors.textPrimary,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.border,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'QR Code Standar\nPembayaran Nasional',
                                style: TextStyle(
                                  fontSize: 6,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                  height: 1.1,
                                ),
                              ),
                            ),
                          ],
                        ),
                        // GPN Red/Blue eagle mark
                        Row(
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: const BoxDecoration(
                                color: AppColors.danger,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              'GPN',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.danger,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // QR Code Frame with Red corners
                    Container(
                      width: 210,
                      height: 210,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border, width: 1),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Indonesian QRIS Red Corner Accents
                          Positioned(
                            top: 0,
                            left: 0,
                            child: Container(width: 24, height: 4, color: AppColors.danger),
                          ),
                          Positioned(
                            top: 0,
                            left: 0,
                            child: Container(width: 4, height: 24, color: AppColors.danger),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(width: 24, height: 4, color: AppColors.danger),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(width: 4, height: 24, color: AppColors.danger),
                          ),

                          // QR Pattern (Midtrans dynamic QRIS / Custom Graphic)
                          _buildQrContent(),

                          // Center HotPay Mini Mark
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.primary, width: 1.5),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.local_fire_department_rounded,
                                color: AppColors.primary,
                                size: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Timer Pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF2E8),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFFFD8BF), width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.timer_outlined, size: 14, color: AppColors.primary),
                          const SizedBox(width: 6),
                          Text(
                            'Bayar sebelum $_formattedTimer',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Instruction Text
                    const Text(
                      'Pindai kode QR di atas menggunakan aplikasi e-wallet atau mobile banking favorit Anda',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textLight,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (_error != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFFB91C1C)),
                  ),
                ),
                const SizedBox(height: 12),
                CustomButton(
                  type: ButtonType.outline,
                  text: widget.item == null ? 'KEMBALI' : 'COBA LAGI',
                  onPressed: widget.item == null ? () => Navigator.pop(context) : _createOrder,
                ),
                const SizedBox(height: 14),
              ] else if (_isSimulated && !_creating) ...[
                CustomButton(
                  type: ButtonType.outline,
                  text: 'SIMULASIKAN PEMBAYARAN (MODE DEV)',
                  leadingIcon: const Icon(Icons.bug_report_outlined, size: 18, color: AppColors.textPrimary),
                  onPressed: _simulate,
                ),
                const SizedBox(height: 14),
              ],

              // Sandbox: pembayaran dilunasi oleh Midtrans (bukan aplikasi), supaya status selalu sama.
              if (_environment == 'sandbox' && _error == null && !_creating && (_qrCodeUrl ?? '').isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7E6),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFFDE0A8)),
                  ),
                  child: const Text(
                    'MODE SANDBOX (bukan uang nyata). Salin URL QR, tempel di QRIS Simulator Midtrans '
                    '(simulator.sandbox.midtrans.com/v2/qris/index), lalu klik Pay. Aplikasi akan otomatis '
                    'mendeteksi pembayaran dari Midtrans.',
                    style: TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 10),
                CustomButton(
                  type: ButtonType.outline,
                  text: 'SALIN URL QR (SIMULATOR MIDTRANS)',
                  leadingIcon: const Icon(Icons.link_rounded, size: 18, color: AppColors.textPrimary),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await Clipboard.setData(ClipboardData(text: _qrCodeUrl!));
                    messenger.showSnackBar(
                      const SnackBar(content: Text('URL QR disalin. Tempel di QRIS Simulator Midtrans.')),
                    );
                  },
                ),
                const SizedBox(height: 14),
              ],

              // Status menunggu pembayaran (diperbarui dari server tiap 3 detik)
              if (_error == null && !_creating)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.kioskBannerBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.kioskBannerBorder),
                ),
                child: const Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.success,
                      ),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Menunggu pembayaran QRIS... Sistem vending mesin otomatis mendeteksi transaksi Anda.',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF047857),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQrContent() {
    if (_creating) {
      return const SizedBox(
        width: 170,
        height: 170,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final hasQrString = (_qrString ?? '').isNotEmpty;
    final hasQrUrl = (_qrCodeUrl ?? '').isNotEmpty;
    if (_error != null || (!hasQrString && !hasQrUrl)) {
      return const SizedBox(
        width: 170,
        height: 170,
        child: Center(
          child: Icon(Icons.qr_code_2_rounded, size: 72, color: Color(0xFFD1D5DB)),
        ),
      );
    }

    // Utama: QR digambar di perangkat dari qr_string. Tidak bergantung pada unduhan gambar dari
    // server lain (bisa gagal, terutama di Flutter Web karena CORS) dan tidak mengirim isi
    // pembayaran ke layanan pihak ketiga.
    if (hasQrString) {
      return QrImageView(
        data: _qrString!,
        size: 170,
        padding: EdgeInsets.zero,
        backgroundColor: Colors.white,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
      );
    }

    // Cadangan bila server hanya mengirim URL gambar dari Midtrans.
    return Image.network(
      _qrCodeUrl!,
      width: 170,
      height: 170,
      fit: BoxFit.contain,
      loadingBuilder: (c, child, p) => p == null
          ? child
          : const SizedBox(width: 170, height: 170, child: Center(child: CircularProgressIndicator())),
      errorBuilder: (c, e, st) => const SizedBox(
        width: 170,
        height: 170,
        child: Center(
          child: Text(
            'QR gagal dimuat.\nKembali lalu pesan ulang.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12),
          ),
        ),
      ),
    );
  }
}
