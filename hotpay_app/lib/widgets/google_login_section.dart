import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/services/api_service.dart';
import '../core/services/google_auth_service.dart';
import '../core/services/google_web_button.dart';
import '../core/utils/auth_flow.dart';
import 'auth_widgets.dart';

/// Label "ATAU ..." + tombol Google, lengkap dengan alur login ke backend.
/// Dipakai di layar Masuk. Akun Google tidak punya kata sandi/nomor HP,
/// jadi hanya bisa masuk lewat tombol ini.
class GoogleLoginSection extends StatefulWidget {
  final String label;

  /// true = teks tombol "Daftar dengan Google" (layar Daftar); false = "Login dengan Google".
  final bool signUp;

  const GoogleLoginSection({super.key, this.label = 'ATAU', this.signUp = false});

  @override
  State<GoogleLoginSection> createState() => _GoogleLoginSectionState();
}

class _GoogleLoginSectionState extends State<GoogleLoginSection> {
  bool _loading = false;
  StreamSubscription<dynamic>? _sub;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) _initWeb();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  /// Web: tombol resmi Google mengirim hasil login lewat event.
  Future<void> _initWeb() async {
    try {
      await GoogleAuthService.init();
      _sub = GoogleAuthService.events.listen((event) {
        final token = GoogleAuthService.idTokenFromEvent(event);
        if (token != null) _loginWithIdToken(token);
      }, onError: (_) {});
    } catch (e) {
      if (mounted) showAuthSnack(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Android/iOS: buka pemilih akun Google lalu login ke backend.
  Future<void> _signIn() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final idToken = await GoogleAuthService.getIdToken();
      if (idToken == null) return; // pengguna membatalkan
      await _loginWithIdToken(idToken);
    } catch (e) {
      if (mounted) showAuthSnack(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loginWithIdToken(String idToken) async {
    final result = await ApiService.googleLogin(idToken: idToken);
    if (!mounted) return;
    if (result['success'] == true) {
      finishGoogleLogin(context, result);
    } else {
      showAuthSnack(context, result['message']?.toString() ?? 'Masuk dengan Google gagal.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AuthOrDivider(widget.label),
        const SizedBox(height: 14),
        _button(),
      ],
    );
  }

  Widget _button() {
    if (kIsWeb) {
      return Center(
        child: SizedBox(width: 280, height: 44, child: renderGoogleWebButton(signUp: widget.signUp)),
      );
    }
    return Container(
      width: double.infinity,
      height: 50,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: const Color(0xFFE3E6F7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(25),
          onTap: _signIn,
          child: Center(
            child: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ShaderMask(
                        shaderCallback: (bounds) => const SweepGradient(
                          colors: [
                            Color(0xFF4285F4),
                            Color(0xFF34A853),
                            Color(0xFFFBBC05),
                            Color(0xFFEA4335),
                            Color(0xFF4285F4),
                          ],
                          stops: [0.0, 0.3, 0.5, 0.75, 1.0],
                        ).createShader(bounds),
                        blendMode: BlendMode.srcIn,
                        child: const Text(
                          'G',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        widget.signUp ? 'Daftar dengan Google' : 'Login dengan Google',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF2B2B3A),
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
