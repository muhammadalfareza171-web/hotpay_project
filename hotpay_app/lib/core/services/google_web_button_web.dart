import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Web: tombol resmi Google. Google hanya mengizinkan penyesuaian terbatas
/// (tema, bentuk, lebar, teks); isi tombolnya tidak bisa diganti dengan desain sendiri.
Widget renderGoogleWebButton({bool signUp = false}) => web.renderButton(
      configuration: web.GSIButtonConfiguration(
        type: web.GSIButtonType.standard,
        theme: web.GSIButtonTheme.outline,
        size: web.GSIButtonSize.medium,
        // Login: "Login dengan Google"; Daftar: "Daftar dengan Google" (Google melokalkan teksnya).
        text: signUp ? web.GSIButtonText.signupWith : web.GSIButtonText.signinWith,
        shape: web.GSIButtonShape.pill,
        logoAlignment: web.GSIButtonLogoAlignment.center,
        minimumWidth: 260, // batas maksimum dari Google: 400
        locale: 'id',
      ),
    );
