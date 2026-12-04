// Simpan / bagikan berkas (PDF atau PNG) dari memori, di semua platform.
//
// - Web          : browser langsung mengunduh berkas ke folder Unduhan.
// - Android/iOS  : berkas dibuka lewat lembar bagikan sistem, dari sana pengguna memilih
//                  "Simpan ke Berkas/Drive/Galeri" atau mengirim lewat WhatsApp, email, dst.
//
// Implementasi dipilih saat kompilasi (conditional export) supaya `dart:io` tidak
// ikut terbawa ke build web dan `package:web` tidak ikut terbawa ke build mobile.
export 'file_exporter_stub.dart'
    if (dart.library.js_interop) 'file_exporter_web.dart'
    if (dart.library.io) 'file_exporter_io.dart';
