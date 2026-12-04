import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

enum SaveOutcome { downloaded, sharedSheet, failed }

Future<File> _writeTemp(Uint8List bytes, String fileName) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return file;
}

/// Mobile/desktop: buka lembar bagikan sistem agar pengguna bisa memilih
/// "Simpan ke Berkas / Drive / Galeri".
Future<SaveOutcome> saveFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async {
  try {
    final file = await _writeTemp(bytes, fileName);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType, name: fileName)],
        fileNameOverrides: [fileName],
        subject: fileName,
      ),
    );
    return SaveOutcome.sharedSheet;
  } catch (e) {
    debugPrint('saveFile error: $e');
    return SaveOutcome.failed;
  }
}

Future<bool> shareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  String? text,
  String? subject,
}) async {
  try {
    final file = await _writeTemp(bytes, fileName);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType, name: fileName)],
        fileNameOverrides: [fileName],
        text: text,
        subject: subject,
      ),
    );
    return true;
  } catch (e) {
    debugPrint('shareFile error: $e');
    return false;
  }
}
