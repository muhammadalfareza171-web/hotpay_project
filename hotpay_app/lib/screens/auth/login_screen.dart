import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/guest_mode.dart';
import '../../core/utils/session.dart';
import '../../core/utils/operator_session.dart';
import '../../widgets/auth_widgets.dart';
import '../../widgets/google_login_section.dart';
import '../../core/services/api_service.dart';
import 'forgot_password_dialog.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  /// true saat datang dari layar Daftar (pill tab meluncur)
  final bool animateTab;

  const LoginScreen({super.key, this.animateTab = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _obscurePassword = true;
  bool _loading = false;

  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _goToRegister() {
    Navigator.pushReplacement(
      context,
      AuthPageRoute(
        page: const RegisterScreen(animateTab: true),
        name: '/register',
        fromRight: true,
      ),
    );
  }

  void _submit() async {
    if (_loading) return;
    final rawPhone = _phoneController.text.trim();
    final phone = normalizePhone(rawPhone);
    final password = _passwordController.text;

    if (!isValidPhone(phone)) {
      showAuthSnack(context, 'Masukkan nomor WhatsApp / HP yang valid');
      return;
    }
    if (password.isEmpty) {
      showAuthSnack(context, 'Kata sandi tidak boleh kosong');
      return;
    }

    // ── CEK OPERATOR ──────────────────────────────────────────────
    setState(() => _loading = true);

    // 1) Login pelanggan ke backend (kredensial divalidasi server).
    final loginResult = await ApiService.login(phone: phone, password: password);
    if (!mounted) return;

    if (loginResult['success'] == true) {
      setState(() => _loading = false);
      Session.loginAsUser();
      GuestMode.exit();
      Navigator.pushNamedAndRemoveUntil(context, '/main', (route) => false);
      return;
    }

    // Nomor belum diverifikasi OTP: arahkan ke layar OTP.
    final errors = loginResult['errors'];
    if (loginResult['status'] == 403 && errors is Map && errors['needs_verification'] == true) {
      setState(() => _loading = false);
      showAuthSnack(context, loginResult['message']?.toString() ?? 'Nomor belum diverifikasi.');
      ApiService.sendOtp(phone: phone, action: 'register');
      Navigator.pushNamed(context, '/otp', arguments: phone);
      return;
    }

    // 2) Bukan pelanggan? Coba akun operator (juga divalidasi server).
    if (loginResult['status'] == 401) {
      final opResult = await ApiService.operatorLogin(phone: phone, password: password);
      if (!mounted) return;
      if (opResult['success'] == true) {
        setState(() => _loading = false);
        OperatorSession.loginAsOperator();
        GuestMode.exit();
        Navigator.pushNamedAndRemoveUntil(context, '/operator-main', (route) => false);
        return;
      }
    }

    setState(() => _loading = false);
    showAuthSnack(context, loginResult['message']?.toString() ?? 'Nomor atau kata sandi tidak valid.');
  }

  // Masuk sebagai tamu → riwayat & pesanan akan terkunci.
  void _goAsGuest() {
    Session.loginAsGuest();
    GuestMode.enter();
    Navigator.pushReplacementNamed(context, '/main');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthStyle.bg,
      body: Column(
        children: [
          const AuthHeader(),
          Expanded(
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                child: Column(
                  children: [
                    const AuthHeading(
                      icon: Icons.local_fire_department_rounded,
                      dark: 'Sajian\nHangat,',
                      accent: 'Siap 3 Menit!',
                      subtitle:
                          'Nikmati hidangan langsung\ndari vending machine pintar terdekat.',
                    ),
                    const SizedBox(height: 14),
                    const AuthFeatureChips(),
                    const SizedBox(height: 20),
                    AuthCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AuthTabToggle(
                            loginSelected: true,
                            animateIn: widget.animateTab,
                            onLoginTap: () {},
                            onRegisterTap: _goToRegister,
                          ),
                          const SizedBox(height: 20),
                          _buildLoginForm(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const GoogleLoginSection(),
                    const SizedBox(height: 14),
                    _buildGuestButton(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AuthLabel('Nomor WhatsApp / HP'),
        const SizedBox(height: 6),
        AuthPhoneField(
          controller: _phoneController,
          hint: '812-3456-7890',
        ),
        const SizedBox(height: 16),
        const AuthLabel('Kata Sandi'),
        const SizedBox(height: 6),
        AuthTextField(
          controller: _passwordController,
          icon: Icons.lock_outline_rounded,
          hint: 'Ketik kata sandi Anda',
          obscureText: _obscurePassword,
          trailing: AuthEyeButton(
            obscured: _obscurePassword,
            onTap: () => setState(() => _obscurePassword = !_obscurePassword),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: () => ForgotPasswordDialog.show(context),
            child: const Text(
              'Lupa Kata Sandi?',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AuthStyle.link,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        AuthPrimaryButton(label: 'Masuk', loading: _loading, onTap: _submit),
        const SizedBox(height: 16),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Belum punya akun? ',
                style: TextStyle(fontSize: 12, color: AuthStyle.muted),
              ),
              GestureDetector(
                onTap: _goToRegister,
                child: const Text(
                  'Daftar Sekarang →',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGuestButton() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD9DDF5), width: 1.2),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _goAsGuest,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.shopping_bag_outlined, size: 20, color: AppColors.primary),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pesan Cepat sebagai Tamu',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Tanpa daftar. Riwayat transaksi tidak tersimpan.',
                        style: TextStyle(fontSize: 11, color: AuthStyle.muted),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: AuthStyle.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
