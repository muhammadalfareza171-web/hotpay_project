import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/receipt/receipt_data.dart';
import '../../core/receipt/receipt_share.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/profile_store.dart';
import '../../widgets/auth_widgets.dart';

enum ShareChannel { whatsapp, email }

/// Lembar kecil "Kirim e-struk": isi tujuan (boleh kosong), lalu WhatsApp / aplikasi email
/// langsung terbuka dengan e-struk yang sudah tertulis. Nomor / email akun terisi otomatis.
class ReceiptShareSheet extends StatefulWidget {
  final ReceiptData data;
  final ShareChannel channel;

  const ReceiptShareSheet({super.key, required this.data, required this.channel});

  static Future<void> show(
    BuildContext context, {
    required ReceiptData data,
    required ShareChannel channel,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReceiptShareSheet(data: data, channel: channel),
    );
  }

  @override
  State<ReceiptShareSheet> createState() => _ReceiptShareSheetState();
}

class _ReceiptShareSheetState extends State<ReceiptShareSheet> {
  static const Color _waGreen = Color(0xFF25D366);
  static const Color _waDark = Color(0xFF128C7E);
  static const Color _mailBlue = Color(0xFF3B82F6);

  late final TextEditingController _controller;
  String? _error;
  bool _opening = false;

  bool get _isWa => widget.channel == ShareChannel.whatsapp;
  Color get _accent => _isWa ? _waDark : _mailBlue;

  @override
  void initState() {
    super.initState();
    final profile = ProfileStore.instance;
    var initial = '';
    if (_isWa) {
      initial = normalizePhone(profile.phone); // tanpa 0 / 62; "+62" sudah tampil di kolom
    } else if (ReceiptShare.isValidEmail(profile.email) && !profile.email.endsWith('@hotpay.local')) {
      initial = profile.email.trim();
    }
    _controller = TextEditingController(text: initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// [useRecipient] false = abaikan isian, biarkan pengguna memilih kontak / penerima sendiri.
  Future<void> _send({required bool useRecipient}) async {
    if (_opening) return;
    final typed = useRecipient ? _controller.text.trim() : '';

    if (typed.isNotEmpty) {
      if (_isWa && !isValidPhone(normalizePhone(typed))) {
        setState(() => _error = 'Nomor WhatsApp tidak valid. Contoh: 812-3456-7890');
        return;
      }
      if (!_isWa && !ReceiptShare.isValidEmail(typed)) {
        setState(() => _error = 'Alamat email tidak valid. Contoh: nama@email.com');
        return;
      }
    }

    setState(() {
      _error = null;
      _opening = true;
    });

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final d = widget.data;

    // Email + alamat terisi: kirim lewat server supaya benar-benar masuk ke inbox.
    if (!_isWa && typed.isNotEmpty) {
      final r = await ApiService.emailReceipt(orderCode: d.orderCode, email: typed);
      if (!mounted) return;
      if (r.ok) {
        navigator.pop();
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('E-struk terkirim ke $typed. Cek kotak masuk atau folder spam.')));
      } else {
        setState(() {
          _opening = false;
          _error = r.message.isNotEmpty ? r.message : 'E-struk gagal dikirim. Silakan coba lagi.';
        });
      }
      return;
    }
    if (!_isWa && useRecipient && typed.isEmpty) {
      setState(() {
        _opening = false;
        _error = 'Isi alamat email tujuan, atau pilih "Pilih penerima di aplikasi email".';
      });
      return;
    }

    final ok = _isWa
    ? await ReceiptShare.openWhatsApp(phone: typed, text: d.shareText)
    : await ReceiptShare.openEmail(
        to: typed,
        subject: 'E-Struk HotPay ${d.orderLabel}',
        body: d.emailBody,
      );

    if (!mounted) return;
    if (ok) {
      navigator.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(_isWa
              ? 'WhatsApp dibuka. Tekan kirim untuk mengirim e-struk.'
              : 'Aplikasi email dibuka. Periksa lalu kirim e-struknya.'),
        ));
    } else {
      setState(() {
        _opening = false;
        _error = _isWa
            ? 'WhatsApp tidak bisa dibuka di perangkat ini. Coba "Bagikan file PDF" atau salin nomor transaksi.'
            : 'Aplikasi email tidak ditemukan di perangkat ini. Coba "Bagikan file PDF" atau salin nomor transaksi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final preview = _isWa ? widget.data.shareText : widget.data.emailBody;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _accent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _isWa ? Icons.chat_rounded : Icons.mail_rounded,
                        color: _accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isWa ? 'Kirim lewat WhatsApp' : 'Kirim lewat Email',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'E-struk ${widget.data.orderLabel} langsung tertulis di pesan.',
                            style: const TextStyle(fontSize: 12, color: AppColors.textLight),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                AuthLabel(_isWa ? 'Nomor WhatsApp tujuan' : 'Email tujuan'),
                const SizedBox(height: 6),
                if (_isWa)
                  AuthPhoneField(
                    controller: _controller,
                    hint: '812-3456-7890',
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(useRecipient: true),
                  )
                else
                  AuthTextField(
                    controller: _controller,
                    icon: Icons.alternate_email_rounded,
                    hint: 'nama@email.com',
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(useRecipient: true),
                  ),
                const SizedBox(height: 6),
                Text(
                  _isWa
                      ? 'Kosongkan bila ingin memilih kontak langsung di WhatsApp.'
                      : 'E-struk dikirim langsung dari HotPay ke email ini.',
                  style: const TextStyle(fontSize: 11, color: AppColors.textLight),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.dangerLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.danger),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.danger,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    preview,
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _ActionButton(
                  label: _isWa ? 'Buka WhatsApp' : 'Kirim ke Email',
                  icon: Icons.send_rounded,
                  gradient: _isWa
                      ? const [_waGreen, _waDark]
                      : const [Color(0xFF60A5FA), _mailBlue],
                  loading: _opening,
                  onTap: () => _send(useRecipient: true),
                ),
                const SizedBox(height: 6),
                Center(
                  child: TextButton(
                    onPressed: _opening ? null : () => _send(useRecipient: false),
                    child: Text(
                      _isWa ? 'Pilih kontak sendiri di WhatsApp' : 'Pilih penerima di aplikasi email',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _accent,
                      ),
                    ),
                  ),
                ),
                Center(
                  child: TextButton.icon(
                    onPressed: _opening
                        ? null
                        : () {
                            final messenger = ScaffoldMessenger.of(context);
                            Clipboard.setData(ClipboardData(text: preview));
                            Navigator.of(context).pop();
                            messenger
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                const SnackBar(content: Text('Isi e-struk disalin ke papan klip.')),
                              );
                          },
                    icon: const Icon(Icons.copy_rounded, size: 15, color: AppColors.textLight),
                    label: const Text(
                      'Salin isi e-struk',
                      style: TextStyle(fontSize: 12, color: AppColors.textLight),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final List<Color> gradient;
  final bool loading;
  final VoidCallback onTap;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.gradient,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 52,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: gradient),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: gradient.last.withValues(alpha: 0.30),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: loading ? null : onTap,
          child: Center(
            child: loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, color: Colors.white, size: 19),
                      const SizedBox(width: 8),
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
