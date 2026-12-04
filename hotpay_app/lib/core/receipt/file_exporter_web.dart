import 'dart:js_interop';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:web/web.dart' as web;

enum SaveOutcome { downloaded, sharedSheet, failed }

/// Web: picu unduhan browser (tautan sementara ke Blob).
Future<SaveOutcome> saveFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async {
  try {
    final blob = web.Blob(
      <JSAny>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);

    final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
    anchor.href = url;
    anchor.download = fileName;
    anchor.style.display = 'none';
    web.document.body!.append(anchor);
    anchor.click();
    anchor.remove();

    // Beri waktu browser memulai unduhan sebelum tautan dicabut.
    Future<void>.delayed(const Duration(seconds: 2), () => web.URL.revokeObjectURL(url));
    return SaveOutcome.downloaded;
  } catch (e) {
    debugPrint('saveFile(web) error: $e');
    return SaveOutcome.failed;
  }
}

/// Web: pakai Web Share API bila browser mendukung berkas; bila tidak, berkas diunduh.
Future<bool> shareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  String? text,
  String? subject,
}) async {
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
        fileNameOverrides: [fileName],
        text: text,
        subject: subject,
      ),
    );
    return true;
  } catch (e) {
    debugPrint('shareFile(web) tidak didukung browser, unduh sebagai gantinya: $e');
    final outcome = await saveFile(bytes: bytes, fileName: fileName, mimeType: mimeType);
    return outcome != SaveOutcome.failed;
  }
}
