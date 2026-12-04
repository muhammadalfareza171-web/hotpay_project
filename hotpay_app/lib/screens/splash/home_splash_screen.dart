import 'package:flutter/material.dart';
import '../splash_screen.dart';

/// Halaman awal aplikasi. Tampilannya satu sumber dengan [SplashScreen]
/// (hero foto menu dari assets/images, judul, 3 kartu fitur, tombol
/// "Mulai Pesan Sekarang") supaya tidak ada dua desain yang berbeda.
class HomeSplashScreen extends StatelessWidget {
  const HomeSplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const SplashScreen();
}
