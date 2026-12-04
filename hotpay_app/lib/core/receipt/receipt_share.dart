import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:url_launcher/url_launcher.dart';

/// Membuka WhatsApp / aplikasi email LANGSUNG dengan isi e-struk yang sudah terisi.
///
/// Cara ini bekerja di Android, iOS, dan web (tanpa lembar bagikan sistem):
///  - WhatsApp : tautan `wa.me` (membuka aplikasi WhatsApp, atau WhatsApp Web di desktop).
///               Nomor diisi -> langsung masuk ke chat nomor itu. Kosong -> pengguna memilih kontak.
///  - Email    : tautan `mailto:` dengan subjek dan isi terisi; penerima boleh kosong.
/// Berkas PDF tidak bisa dilampirkan lewat tautan; untuk lampiran dipakai tombol "Bagikan PDF".
class ReceiptShare {
  ReceiptShare._();

  /// Nomor ke format internasional tanpa plus: 0812-3456 -> 628123456, +62 812.. -> 62812..
  /// Mengembalikan '' bila kosong / tidak masuk akal.
  static String internationalPhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('62')) {
      // sudah internasional
    } else if (digits.startsWith('0')) {
      digits = '62${digits.substring(1)}';
    } else if (digits.startsWith('8')) {
      digits = '62$digits';
    } else {
      return '';
    }
    return (digits.length >= 10 && digits.length <= 15) ? digits : '';
  }

  static bool isValidEmail(String value) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(value.trim());

  static Uri whatsappWebUri({String phone = '', required String text}) {
    final number = internationalPhone(phone);
    return Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}');
  }

  static Uri whatsappAppUri({String phone = '', required String text}) {
    final number = internationalPhone(phone);
    final query = number.isEmpty ? '' : 'phone=$number&';
    return Uri.parse('whatsapp://send?${query}text=${Uri.encodeComponent(text)}');
  }

  /// `mailto:` memerlukan spasi sebagai %20 (bukan '+'), jadi dirakit manual.
  static Uri emailUri({String to = '', required String subject, required String body}) {
    final recipient = to.trim();
    return Uri.parse(
      'mailto:${Uri.encodeComponent(recipient).replaceAll('%40', '@')}'
      '?subject=${Uri.encodeComponent(subject)}'
      '&body=${Uri.encodeComponent(body)}',
    );
  }

  /// Buka WhatsApp. true bila ada aplikasi / halaman yang menerima tautan.
  static Future<bool> openWhatsApp({String phone = '', required String text}) async {
    if (!kIsWeb) {
      // Aplikasi WhatsApp terpasang -> langsung ke sana.
      try {
        if (await launchUrl(
          whatsappAppUri(phone: phone, text: text),
          mode: LaunchMode.externalApplication,
        )) {
          return true;
        }
      } catch (e) {
        debugPrint('whatsapp:// tidak tersedia, pakai wa.me: $e');
      }
    }
    try {
      return await launchUrl(
        whatsappWebUri(phone: phone, text: text),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } catch (e) {
      debugPrint('openWhatsApp error: $e');
      return false;
    }
  }

  /// Buka aplikasi email dengan subjek + isi terisi.
  static Future<bool> openEmail({
    String to = '',
    required String subject,
    required String body,
  }) async {
    try {
      return await launchUrl(
        emailUri(to: to, subject: subject, body: body),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      );
    } catch (e) {
      debugPrint('openEmail error: $e');
      return false;
    }
  }
}
