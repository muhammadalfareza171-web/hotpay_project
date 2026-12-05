import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Font Plus Jakarta Sans untuk layar & sheet operator (sesuai desain Figma).
/// Jika font gagal diunduh (offline pertama kali), Flutter otomatis memakai font bawaan.
class OperatorTheme extends StatelessWidget {
  final Widget child;
  const OperatorTheme({super.key, required this.child});

  /// Terapkan Plus Jakarta Sans ke satu gaya teks (bobot & ukuran tetap dipertahankan).
  /// Dipakai per-gaya (bukan GoogleFonts.plusJakartaSansTextTheme) supaya tidak
  /// bergantung pada tipe TextTheme dari package google_fonts.
  static TextStyle? _jakarta(TextStyle? s) =>
      s == null ? null : GoogleFonts.plusJakartaSans(textStyle: s);

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final t = base.textTheme;
    return Theme(
      data: base.copyWith(
        textTheme: t.copyWith(
          displayLarge: _jakarta(t.displayLarge),
          displayMedium: _jakarta(t.displayMedium),
          displaySmall: _jakarta(t.displaySmall),
          headlineLarge: _jakarta(t.headlineLarge),
          headlineMedium: _jakarta(t.headlineMedium),
          headlineSmall: _jakarta(t.headlineSmall),
          titleLarge: _jakarta(t.titleLarge),
          titleMedium: _jakarta(t.titleMedium),
          titleSmall: _jakarta(t.titleSmall),
          bodyLarge: _jakarta(t.bodyLarge),
          bodyMedium: _jakarta(t.bodyMedium),
          bodySmall: _jakarta(t.bodySmall),
          labelLarge: _jakarta(t.labelLarge),
          labelMedium: _jakarta(t.labelMedium),
          labelSmall: _jakarta(t.labelSmall),
        ),
      ),
      child: child,
    );
  }
}
