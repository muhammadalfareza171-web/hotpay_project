import 'dart:typed_data';

enum SaveOutcome {
  /// Berkas langsung terunduh ke perangkat (web).
  downloaded,

  /// Lembar bagikan sistem dibuka; pengguna memilih tujuan simpan (mobile).
  sharedSheet,

  /// Gagal / tidak didukung.
  failed,
}

Future<SaveOutcome> saveFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async =>
    throw UnsupportedError('Platform ini belum mendukung simpan berkas.');

Future<bool> shareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  String? text,
  String? subject,
}) async =>
    throw UnsupportedError('Platform ini belum mendukung bagikan berkas.');
