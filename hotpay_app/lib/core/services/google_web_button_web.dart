import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Web: tombol resmi Google. Lebar dibatasi Google antara 200 dan 400.
Widget renderGoogleWebButton({bool signUp = false, double width = 280}) {
  final w = width.clamp(200, 400).floorToDouble();
  // Key berubah saat lebar berubah, jadi tombol dibuat ulang.
  return _GoogleButton(key: ValueKey('$signUp-$w'), signUp: signUp, width: w);
}

class _GoogleButton extends StatefulWidget {
  final bool signUp;
  final double width;

  const _GoogleButton({super.key, required this.signUp, required this.width});

  @override
  State<_GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends State<_GoogleButton> {
  // Disimpan sekali, jadi tidak dirender ulang tiap setState (mis. saat mengetik).
  late final Widget _button = web.renderButton(
    configuration: web.GSIButtonConfiguration(
      type: web.GSIButtonType.standard,
      theme: web.GSIButtonTheme.outline,
      size: web.GSIButtonSize.large,
      text: widget.signUp
          ? web.GSIButtonText.signupWith
          : web.GSIButtonText.signinWith,
      shape: web.GSIButtonShape.rectangular,
      logoAlignment: web.GSIButtonLogoAlignment.center,
      minimumWidth: widget.width,
      locale: 'id',
    ),
  );

  @override
  Widget build(BuildContext context) => _button;
}