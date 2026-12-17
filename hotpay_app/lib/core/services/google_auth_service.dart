import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

/// Pembungkus Google Sign-In. Pemilih akun yang tampil adalah milik Google (bukan UI buatan sendiri).
///
/// Jalankan app dengan Web Client ID dari Google Cloud Console:
///   flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=xxxx.apps.googleusercontent.com
///
/// - Android/iOS: [getIdToken] membuka pemilih akun Google.
/// - Web (Chrome): Google mewajibkan tombol resminya; hasilnya datang lewat [events].
class GoogleAuthService {
  GoogleAuthService._();

    static const String _clientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '786702484956-sd74bo3kd0l6msudbuv4gplbqs5jgh48.apps.googleusercontent.com',);

  static Future<void>? _initFuture;

  /// Aman dipanggil berkali-kali: inisialisasi hanya dijalankan sekali.
  static Future<void> init() {
    return _initFuture ??= _doInit();
  }

  static Future<void> _doInit() async {
    if (_clientId.isEmpty) {
      _initFuture = null; // izinkan dicoba lagi setelah dikonfigurasi
      throw Exception('GOOGLE_SERVER_CLIENT_ID belum diatur saat menjalankan aplikasi.');
    }
    try {
      await GoogleSignIn.instance.initialize(
        clientId: kIsWeb ? _clientId : null,
        serverClientId: kIsWeb ? null : _clientId,
      );
    } on StateError catch (e) {
      // Plugin web sudah diinisialisasi sebelumnya (mis. setelah hot restart): aman diabaikan.
      if (!e.message.contains('already been called')) rethrow;
    }
  }

  /// Event login (dipakai di web, saat tombol resmi Google ditekan).
  static Stream<GoogleSignInAuthenticationEvent> get events =>
      GoogleSignIn.instance.authenticationEvents;

  static String? idTokenFromEvent(GoogleSignInAuthenticationEvent event) {
    if (event is GoogleSignInAuthenticationEventSignIn) {
      final token = event.user.authentication.idToken;
      return (token == null || token.isEmpty) ? null : token;
    }
    return null;
  }

  /// Android/iOS: ID Token Google, atau null bila pengguna membatalkan.
  /// Melempar [Exception] dengan pesan yang bisa ditampilkan bila gagal.
  static Future<String?> getIdToken() async {
    await init();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('Google tidak mengembalikan token. Coba lagi.');
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw Exception('Masuk dengan Google gagal (${e.code.name}).');
    }
  }
}
