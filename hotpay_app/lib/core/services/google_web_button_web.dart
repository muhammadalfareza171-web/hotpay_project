import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Web: tombol resmi Google. Google hanya mengizinkan penyesuaian terbatas
/// (tema, bentuk, lebar, teks); isi tombolnya tidak bisa diganti dengan desain sendiri.
/// [width] dibatasi Google antara 200 dan 400.
Widget renderGoogleWebButton({bool signUp = false, double width = 280}) =>
    web.renderButton(
      configuration: web.GSIButtonConfiguration(
        type: web.GSIButtonType.standard,
        theme: web.GSIButtonTheme.outline,
        size: web.GSIButtonSize.large,
        // Masuk: "Login dengan Google"; Daftar: "Daftar dengan Google" (Google melokalkan teksnya).
        text: signUp ? web.GSIButtonText.signupWith : web.GSIButtonText.signinWith,
        shape: web.GSIButtonShape.rectangular,
        logoAlignment: web.GSIButtonLogoAlignment.center,
        minimumWidth: width.clamp(200, 400).toDouble(),
        locale: 'id',
      ),
    );
