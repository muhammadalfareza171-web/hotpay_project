import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/services/api_service.dart';
import '../core/services/google_auth_service.dart';
import '../core/utils/auth_flow.dart';
import 'auth_widgets.dart';
import 'google_auth_button.dart';

/// Label "ATAU MASUK DENGAN" + tombol Google, lengkap dengan alur login ke backend.
/// Dipakai di layar Masuk. Akun Google tidak punya kata sandi/nomor HP,
/// jadi hanya bisa masuk lewat tombol ini.
class GoogleLoginSection extends StatefulWidget {
  final String label;

  /// true = teks tombol "Daftar dengan Google" (layar Daftar); false = "Login dengan Google".
  final bool signUp;

  const GoogleLoginSection({super.key, this.label = 'ATAU MASUK DENGAN', this.signUp = false});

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
    return GoogleAuthButton(
      signUp: widget.signUp,
      loading: _loading,
      onTap: _signIn,
    );
  }
}
