import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/services/google_web_button.dart';
import 'auth_widgets.dart';
import 'press_bounce.dart';

/// Tombol Google yang dipakai bersama oleh layar Masuk dan Daftar.
///
/// Bentuk, lebar, dan tinggi dibuat satu tempat saja supaya kedua layar
/// selalu sama persis: kotak putih selebar kartu, tinggi 50, logo Google
/// dan tulisan "Google" tepat di tengah.
class GoogleAuthButton extends StatelessWidget {
  /// Tinggi tombol (sama di Masuk dan Daftar).
  static const double height = 50;

  /// Dipanggil saat tombol diketuk (Android/iOS). Di web, klik ditangani
  /// tombol resmi Google, jadi [onTap] tidak dipakai.
  final VoidCallback? onTap;
  final bool loading;

  /// true = tombol resmi web bertuliskan "Daftar dengan Google".
  final bool signUp;

  const GoogleAuthButton({
    super.key,
    this.onTap,
    this.loading = false,
    this.signUp = false,
  });

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return _web();

    return PressBounce(
      enabled: !loading && onTap != null,
      child: Container(
        width: double.infinity,
        height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AuthStyle.fieldRadius),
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
          borderRadius: BorderRadius.circular(AuthStyle.fieldRadius),
          onTap: loading ? null : onTap,
          child: Center(
            child: loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/images/google.jpeg',
                        width: 20,
                        height: 20,
                        errorBuilder: (context, error, stackTrace) => const Icon(
                          Icons.g_mobiledata_rounded,
                          size: 26,
                          color: Color(0xFF4285F4),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'Google',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF2B2B3A),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        ),
      ),
    );
  }

  /// Web: tombol resmi Google (isinya tidak bisa diganti), dibuat selebar
  /// kartu dan diletakkan di tengah dengan tinggi baris yang sama.
  Widget _web() {
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth.clamp(200.0, 400.0).toDouble();
          return Center(
            child: SizedBox(
              width: w,
              height: 44,
              child: renderGoogleWebButton(signUp: signUp, width: w),
            ),
          );
        },
      ),
    );
  }
}
