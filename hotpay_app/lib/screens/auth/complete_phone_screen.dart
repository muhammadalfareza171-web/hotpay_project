import 'package:flutter/material.dart';
import '../../core/services/api_service.dart';
import '../../core/utils/guest_mode.dart';
import '../../core/utils/profile_store.dart';
import '../../core/utils/session.dart';
import '../../widgets/auth_widgets.dart';
import 'otp_screen.dart';

/// "Lengkapi Akun": ditampilkan untuk akun yang dibuat lewat Google dan belum punya nomor WhatsApp.
///
/// Alur: isi nomor WA (+ kata sandi opsional) -> OTP WhatsApp -> nomor tersimpan di akun.
/// Setelah itu akun bisa masuk lewat Google ATAU nomor WA + kata sandi (bila sandi dibuat;
/// kalau tidak, sandi bisa dibuat kapan saja lewat "Lupa Kata Sandi").
///
/// Layar ini tidak bisa dilewati (tombol kembali dinonaktifkan); satu-satunya jalan keluar
/// adalah menyelesaikan verifikasi atau keluar dari akun.
class CompletePhoneScreen extends StatefulWidget {
  const CompletePhoneScreen({super.key});

  @override
  State<CompletePhoneScreen> createState() => _CompletePhoneScreenState();
}

class _CompletePhoneScreenState extends State<CompletePhoneScreen> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _syncWithServer();
  }

  /// Bila nomor ternyata sudah tertaut (mis. dilengkapi dari perangkat lain), lewati layar ini.
  Future<void> _syncWithServer() async {
    final profile = await ApiService.getUserProfile();
    if (!mounted || profile == null || profile.needsPhone) return;
    Session.phoneCompleted();
    Navigator.pushNamedAndRemoveUntil(context, '/main', (route) => false);
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;

    final phone = normalizePhone(_phoneController.text.trim());
    final password = _passwordController.text;

    if (!isValidPhone(phone)) {
      showAuthSnack(context, 'Masukkan nomor WhatsApp / HP yang valid');
      return;
    }
    if (password.isNotEmpty && password.length < 8) {
      showAuthSnack(context, 'Kata sandi minimal 8 karakter (atau kosongkan dulu)');
      return;
    }

    setState(() => _loading = true);
    final result = await ApiService.requestPhoneOtp(phone: phone);
    if (!mounted) return;
    setState(() => _loading = false);

    // 429 = OTP baru saja dikirim (jeda kirim ulang): kode sebelumnya masih berlaku, lanjutkan saja.
    final ok = result['success'] == true || result['status'] == 429;
    if (!ok) {
      showAuthSnack(context, result['message']?.toString() ?? 'Kode OTP belum terkirim.');
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OtpScreen(
          phone: phone,
          attachToAccount: true,
          newPassword: password.isEmpty ? null : password,
        ),
      ),
    );
  }

  void _logout() {
    Session.logout();
    ProfileStore.instance.clear();
    GuestMode.exit();
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AuthStyle.bg,
        body: Column(
          children: [
            const AuthHeader(),
            Expanded(
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                  child: Column(
                    children: [
                      const AuthHeading(
                        dark: 'Lengkapi\nAkun Anda,',
                        accent: 'Tinggal 1 Langkah!',
                        subtitle:
                            'Tambahkan nomor WhatsApp untuk notifikasi\npesanan dan opsi masuk tanpa Google.',
                      ),
                      const SizedBox(height: 20),
                      AuthCard(child: _buildForm()),
                      const SizedBox(height: 18),
                      GestureDetector(
                        onTap: _logout,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Text(
                            'Keluar dari akun',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AuthStyle.muted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AuthLabel('Nomor WhatsApp / HP'),
        const SizedBox(height: 6),
        AuthPhoneField(
          controller: _phoneController,
          hint: '812-3456-7890',
        ),
        const SizedBox(height: 6),
        const Text(
          'Kode OTP 4 digit akan dikirim ke WhatsApp nomor ini.',
          style: TextStyle(fontSize: 11, color: AuthStyle.muted),
        ),
        const SizedBox(height: 16),
        const AuthLabel('Kata Sandi (opsional)'),
        const SizedBox(height: 6),
        AuthTextField(
          controller: _passwordController,
          icon: Icons.lock_outline_rounded,
          hint: 'Minimal 8 karakter',
          obscureText: _obscurePassword,
          trailing: AuthEyeButton(
            obscured: _obscurePassword,
            onTap: () => setState(() => _obscurePassword = !_obscurePassword),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Isi agar bisa masuk dengan nomor WhatsApp + kata sandi. '
          'Boleh dikosongkan; bisa dibuat nanti lewat "Lupa Kata Sandi".',
          style: TextStyle(fontSize: 11, color: AuthStyle.muted, height: 1.4),
        ),
        const SizedBox(height: 20),
        AuthPrimaryButton(
          label: _loading ? 'Mengirim kode...' : 'Kirim Kode OTP',
          onTap: _submit,
        ),
      ],
    );
  }
}
