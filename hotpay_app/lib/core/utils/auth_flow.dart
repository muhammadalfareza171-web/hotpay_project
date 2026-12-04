import 'package:flutter/material.dart';
import 'guest_mode.dart';
import 'session.dart';

/// Dipanggil setelah server menerbitkan token login (hasil `ApiService.googleLogin`).
///
/// Akun Google belum punya nomor WhatsApp: pengguna diarahkan ke layar "Lengkapi Akun"
/// (verifikasi OTP + kata sandi opsional). Akun yang sudah lengkap langsung ke halaman utama.
void finishGoogleLogin(BuildContext context, Map<String, dynamic> result) {
  final data = result['data'];
  final user = data is Map ? data['user'] : null;
  final needsPhone = user is Map && user['needs_phone'] == true;

  Session.loginAsUser(needsPhone: needsPhone);
  GuestMode.exit();
  Navigator.pushNamedAndRemoveUntil(
    context,
    needsPhone ? '/complete-phone' : '/main',
    (route) => false,
  );
}
