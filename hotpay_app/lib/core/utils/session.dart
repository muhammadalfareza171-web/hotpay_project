import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';

/// Status sesi pengguna.
///
/// - `isLoggedIn` -> user punya token login yang diterbitkan server (disimpan di HP),
///   sehingga setelah aplikasi dibuka ulang user langsung masuk. Bila server menolak
///   token (kedaluwarsa/dicabut) ApiService.onUnauthorized akan memanggil [logout].
/// - `isGuest`    -> masuk sebagai tamu. TIDAK disimpan.
class Session {
  Session._();

  static const String _kLoggedIn = 'is_logged_in';
  static const String _kNeedsPhone = 'needs_phone';
  static SharedPreferences? _prefs;

  static bool isGuest = false;
  static bool isLoggedIn = false;

  /// Akun Google yang belum menautkan nomor WhatsApp: aplikasi menahan pengguna di layar
  /// "Lengkapi Akun" sampai nomor terverifikasi (disimpan agar tetap berlaku setelah aplikasi ditutup).
  static bool needsPhone = false;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final token = await ApiService.getToken();
    // Flag lama tanpa token berarti sesi palsu/lama: anggap belum login.
    isLoggedIn = (_prefs?.getBool(_kLoggedIn) ?? false) && token != null && token.isNotEmpty;
    isGuest = false;
    needsPhone = isLoggedIn && (_prefs?.getBool(_kNeedsPhone) ?? false);
  }

  static void loginAsGuest() {
    isGuest = true;
    isLoggedIn = false;
    needsPhone = false;
    _prefs?.setBool(_kLoggedIn, false);
    _prefs?.remove(_kNeedsPhone);
  }

  /// Panggil HANYA setelah server menerbitkan token (login / verifikasi OTP berhasil).
  /// [needsPhone] true bila akun (Google) belum punya nomor WhatsApp.
  static void loginAsUser({bool needsPhone = false}) {
    isGuest = false;
    isLoggedIn = true;
    Session.needsPhone = needsPhone;
    _prefs?.setBool(_kLoggedIn, true);
    if (needsPhone) {
      _prefs?.setBool(_kNeedsPhone, true);
    } else {
      _prefs?.remove(_kNeedsPhone);
    }
  }

  /// Nomor WhatsApp sudah terverifikasi: lepas penahan layar "Lengkapi Akun".
  static void phoneCompleted() {
    needsPhone = false;
    _prefs?.remove(_kNeedsPhone);
  }

  /// Keluar: cabut token di server (best effort) dan hapus sesi lokal.
  static void logout() {
    isGuest = false;
    isLoggedIn = false;
    needsPhone = false;
    _prefs?.remove(_kLoggedIn);
    _prefs?.remove(_kNeedsPhone);
    ApiService.logout();
  }

  /// Hapus sesi lokal saja (dipakai saat token sudah ditolak server).
  static void expire() {
    isGuest = false;
    isLoggedIn = false;
    needsPhone = false;
    _prefs?.remove(_kLoggedIn);
    _prefs?.remove(_kNeedsPhone);
  }
}
