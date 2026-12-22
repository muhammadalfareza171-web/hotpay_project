import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/order_session.dart';
import '../../widgets/hotpay_app_bar.dart';
import '../../widgets/app_image.dart';
import '../../widgets/stagger_reveal.dart';

class HelpScreen extends StatefulWidget {
  final String orderId;
  final String kiosLocation;

  const HelpScreen({
    super.key,
    this.orderId = '',
    this.kiosLocation = '',
  });

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String get _orderId => widget.orderId.isEmpty ? OrderSession.orderLabel : widget.orderId;
  String get _kiosLocation {
    if (widget.kiosLocation.isNotEmpty) return widget.kiosLocation;
    final kiosk = OrderSession.kiosk;
    final slot = OrderSession.slot;
    if (kiosk == '-') return ''; // belum ada pesanan: server memakai lokasi kios utama
    return slot == '-' ? kiosk : '$kiosk $slot';
  }

  /// Kontak dari server (GET /support). null selama dimuat / bila gagal.
  Map<String, dynamic>? _support;

  @override
  void initState() {
    super.initState();
    _loadSupport();
  }

  Future<void> _loadSupport() async {
    final data = await ApiService.getSupport(order: _orderId, location: _kiosLocation);
    if (mounted && data != null) setState(() => _support = data);
  }

  String _text(String key) => _support?[key]?.toString() ?? '';

  bool get _operatorOnline => _support?['operator_online'] == true;
  String get _operatorName => _text('operator_name').isEmpty ? 'Tim Operator' : _text('operator_name');
  String get _whatsappUrl => _text('whatsapp_url');
  String get _phone => _text('phone');
  String get _email => _text('support_email').isEmpty ? 'support@hotpay.id' : _text('support_email');

  /// Draf yang ditampilkan = pesan yang benar-benar terkirim lewat WhatsApp.
  String get _draft => _text('whatsapp_message').isNotEmpty
      ? _text('whatsapp_message')
      : 'Halo Operator HotPay, saya mengalami kendala dispenser di ${_kiosLocation.isEmpty ? 'kios HotPay' : _kiosLocation} untuk Order $_orderId.';

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<void> _openWhatsApp() async {
    // Bila data belum sampai (jaringan lambat), coba ambil lagi sekali.
    if (_whatsappUrl.isEmpty) await _loadSupport();
    if (_whatsappUrl.isEmpty) {
      _snack('Nomor WhatsApp operator belum tersedia. Periksa koneksi lalu coba lagi.');
      return;
    }
    final ok = await _open(Uri.parse(_whatsappUrl));
    if (!ok) _snack('Tidak bisa membuka WhatsApp. Pastikan aplikasi WhatsApp terpasang.');
  }

  Future<void> _call() async {
    if (_phone.isEmpty) {
      _snack('Nomor telepon belum tersedia.');
      return;
    }
    final ok = await _open(Uri(scheme: 'tel', path: _phone.replaceAll(RegExp(r'[^0-9+]'), '')));
    if (!ok) _snack('Tidak bisa membuka aplikasi telepon.');
  }

  Future<void> _sendEmail() async {
    final ok = await _open(Uri(
      scheme: 'mailto',
      path: _email,
      queryParameters: {'subject': 'Bantuan HotPay - Order $_orderId'},
    ));
    if (!ok) _snack('Tidak bisa membuka aplikasi email. Kirim ke $_email');
  }

  static const _pageBg = Color(0xFFF6F5FC);
  static const _lavender = Color(0xFFE6E5F9);
  static const _draftBg = Color(0xFFF0EFFC);
  static const _peach = Color(0xFFFFE0D0);
  static const _waGreen = Color(0xFF12B886);
  static const _greenText = Color(0xFF047857);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageBg,
      appBar: const HotPayAppBar(
        showBackButton: true,
        showProfile: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Badge layanan darurat
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _peach,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.support_agent_rounded, size: 13, color: AppColors.primaryDark),
                    SizedBox(width: 5),
                    Text(
                      'LAYANAN DARURAT KIOS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Judul
              const Text(
                'Ada Kendala Saat Mengambil\nMakanan?',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tim operasional HotPay siap merespons langsung',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),

              StaggerReveal(index: 0, child: _buildOperatorCard(context)),
              const SizedBox(height: 22),

              // Kanal bantuan tambahan
              StaggerReveal(
                index: 1,
                child: const Row(
                  children: [
                    Icon(Icons.support_agent_rounded, size: 16, color: AppColors.primaryDark),
                    SizedBox(width: 8),
                    Text(
                      'Kanal Bantuan Tambahan',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: StaggerReveal(
                      index: 2,
                      child: _buildContactCard(
                        icon: Icons.phone_in_talk_rounded,
                        title: 'Bebas Pulsa 24 Jam',
                        value: _phone.isEmpty ? '-' : _phone,
                        onTap: _call,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StaggerReveal(
                      index: 3,
                      child: _buildContactCard(
                        icon: Icons.alternate_email_rounded,
                        title: 'Email Dukungan',
                        value: _email,
                        onTap: _sendEmail,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Kartu operator: status, foto, draf pesan, tombol WhatsApp
  // ---------------------------------------------------------------------------
  Widget _buildOperatorCard(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status operator + ID
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _operatorOnline ? AppColors.success : AppColors.textMuted,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _operatorOnline ? 'Operator Lapangan Online' : 'Operator Lapangan (balasan bisa lebih lambat)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _operatorOnline ? _greenText : AppColors.textMuted,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _lavender,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _operatorName,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Foto operator: sisi kiri membulat, melebar sampai tepi kanan kartu
          const Padding(
            padding: EdgeInsets.only(left: 16),
            child: AppImage(
              assetPath: 'assets/images/operator.jpg',
              placeholderLabel: 'Operator Lapangan HotPay',
              width: double.infinity,
              height: 190,
              fit: BoxFit.cover,
              borderRadius: BorderRadius.horizontal(left: Radius.circular(100)),
              fallbackIcon: Icons.support_agent_rounded,
            ),
          ),
          const SizedBox(height: 14),

          // Instruksi
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Kirim pesan instan dengan ID mesin, ID pesanan dan detail kompartemen untuk penanganan langsung.',
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Draf pesan otomatis
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _draftBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.short_text_rounded, size: 14, color: AppColors.textMuted),
                      SizedBox(width: 4),
                      Text(
                        'Draf Pesan Otomatis:',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textMuted,
                        ),
                      ),
                      Spacer(),
                      Text(
                        'Siap Kirim',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '"$_draft"',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontStyle: FontStyle.italic,
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Tombol WhatsApp
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: _openWhatsApp,
                child: Ink(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  decoration: BoxDecoration(
                    color: _waGreen,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: _waGreen.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.chat_rounded, color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _operatorOnline ? 'Chat WhatsApp Operator (Respon < 2 Mnt)' : 'Chat WhatsApp Operator',
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Kartu kontak (telepon / email)
  // ---------------------------------------------------------------------------
  Widget _buildContactCard({
    required IconData icon,
    required String title,
    required String value,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _peach,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: AppColors.primaryDark, size: 18),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}