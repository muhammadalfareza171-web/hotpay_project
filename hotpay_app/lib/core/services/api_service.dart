import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/menu_item.dart';
import '../../models/order_model.dart';
import '../../models/user_profile.dart';

/// Hasil standar semua panggilan API.
class ApiResult {
  final bool ok;
  final int status;
  final String message;
  final dynamic data;
  final dynamic errors;

  const ApiResult({
    required this.ok,
    required this.status,
    required this.message,
    this.data,
    this.errors,
  });

  Map<String, dynamic> get dataMap =>
      data is Map<String, dynamic> ? data as Map<String, dynamic> : <String, dynamic>{};

  /// Peta lama yang dipakai layar-layar auth: {success, message, data}.
  Map<String, dynamic> toLegacy() => {
        'success': ok,
        'message': message,
        'data': data,
        'errors': errors,
        'status': status,
      };
}

/// Klien HTTP ke backend Laravel HotPay. Semua data berasal dari server/database.
class ApiService {
  ApiService._();

  static const String _kTokenKey = 'hotpay_auth_token';
  static const String _kBaseUrlKey = 'hotpay_api_base_url';

  /// Dipanggil saat server menolak token (kedaluwarsa / dicabut). Diisi di main.dart.
  static void Function()? onUnauthorized;

  /// Alamat backend. Bisa diganti saat build:
  /// flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000/api
  static const String _definedBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get defaultBaseUrl {
    if (_definedBaseUrl.isNotEmpty) return _definedBaseUrl;
    if (kIsWeb) return 'http://127.0.0.1:8000/api';
    try {
      if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
        return 'http://127.0.0.1:8000/api';
      }
    } catch (_) {}
    // IP Wi-Fi laptop yang menjalankan server; dipakai HP fisik & emulator Android.
    // Ganti di sini bila IP laptop berubah (cek dengan `ipconfig`), atau pakai:
    //   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api (emulator)
    return 'http://192.168.100.8:8000/api';
  }

  static String _baseUrl = '';

  static Future<String> getBaseUrl() async {
    if (_baseUrl.isNotEmpty) return _baseUrl;
    final prefs = await SharedPreferences.getInstance();
    _baseUrl = _definedBaseUrl.isNotEmpty
        ? _definedBaseUrl
        : (prefs.getString(_kBaseUrlKey) ?? defaultBaseUrl);
    return _baseUrl;
  }

  static Future<void> setBaseUrl(String url) async {
    _baseUrl = url.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBaseUrlKey, _baseUrl);
  }

  // ---------------------------------------------------------------- token
  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kTokenKey);
  }

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTokenKey, token);
    _guestToken = null; // sudah login: token tamu tidak dipakai lagi
  }

  static Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kTokenKey);
  }

  /// Token pembelian sebagai tamu (KF12). Server menerbitkannya saat checkout tanpa login;
  /// tanpa token ini tamu tidak bisa memantau status pembayaran / pesanannya sendiri (404).
  /// Hanya disimpan di memori: tamu memang tidak punya riwayat.
  static String? _guestToken;

  static Future<Map<String, String>> _headers({bool auth = true}) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (auth) {
      final token = await getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      } else if (_guestToken != null && _guestToken!.isNotEmpty) {
        headers['X-Guest-Token'] = _guestToken!;
      }
    }
    return headers;
  }

  // ----------------------------------------------------------------- core
  static Future<ApiResult> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool auth = true,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    try {
      final base = await getBaseUrl();
      var uri = Uri.parse('$base$path');
      if (query != null && query.isNotEmpty) {
        uri = uri.replace(queryParameters: query);
      }
      final headers = await _headers(auth: auth);
      final hadToken = headers.containsKey('Authorization');

      late http.Response res;
      switch (method) {
        case 'POST':
          res = await http.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(timeout);
          break;
        case 'PUT':
          res = await http.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(timeout);
          break;
        case 'DELETE':
          res = await http.delete(uri, headers: headers).timeout(timeout);
          break;
        default:
          res = await http.get(uri, headers: headers).timeout(timeout);
      }
      return _parse(res, hadToken: hadToken);
    } on SocketException {
      return const ApiResult(ok: false, status: 0, message: 'Tidak dapat terhubung ke server. Periksa koneksi internet / alamat backend.');
    } on http.ClientException {
      return const ApiResult(ok: false, status: 0, message: 'Tidak dapat terhubung ke server. Periksa koneksi internet / alamat backend.');
    } catch (e) {
      debugPrint('API $method $path error: $e');
      return const ApiResult(ok: false, status: 0, message: 'Server tidak merespons. Coba lagi sebentar lagi.');
    }
  }

  static ApiResult _parse(http.Response res, {required bool hadToken}) {
    dynamic json;
    try {
      json = jsonDecode(res.body);
    } catch (_) {
      json = null;
    }
    final map = json is Map<String, dynamic> ? json : <String, dynamic>{};

    var message = map['message']?.toString() ?? '';
    final errors = map['errors'];
    // Validasi Laravel: ambil pesan pertama yang bermakna.
    if (res.statusCode == 422 && errors is Map && errors.isNotEmpty) {
      final first = errors.values.first;
      if (first is List && first.isNotEmpty) message = first.first.toString();
    }
    if (message.isEmpty) {
      message = res.statusCode >= 500 ? 'Terjadi kesalahan di server.' : 'Permintaan gagal (${res.statusCode}).';
    }

    final ok = res.statusCode >= 200 && res.statusCode < 300;
    if (res.statusCode == 401 && hadToken) {
      clearToken();
      onUnauthorized?.call();
    }
    return ApiResult(ok: ok, status: res.statusCode, message: message, data: map['data'], errors: errors);
  }

  static Future<ApiResult> _multipart(
    String path,
    Map<String, String> fields, {
    Uint8List? file,
    String fileField = 'image',
    String fileName = 'upload.jpg',
  }) async {
    try {
      final base = await getBaseUrl();
      final req = http.MultipartRequest('POST', Uri.parse('$base$path'));
      final headers = await _headers();
      headers.remove('Content-Type');
      req.headers.addAll(headers);
      req.fields.addAll(fields);
      if (file != null) {
        req.files.add(http.MultipartFile.fromBytes(fileField, file, filename: fileName));
      }
      final streamed = await req.send().timeout(const Duration(seconds: 30));
      final res = await http.Response.fromStream(streamed);
      return _parse(res, hadToken: headers.containsKey('Authorization'));
    } catch (e) {
      debugPrint('API multipart $path error: $e');
      return const ApiResult(ok: false, status: 0, message: 'Tidak dapat terhubung ke server.');
    }
  }

  static Future<void> _storeTokenFrom(ApiResult r) async {
    final token = r.dataMap['token'];
    if (r.ok && token is String && token.isNotEmpty) await saveToken(token);
  }

  // ======================================================== MENU / SPLASH
  /// null = gagal memuat (tampilkan pesan error + tombol coba lagi); [] = memang kosong.
  static Future<List<MenuItem>?> getProducts({String? category}) async {
    final r = await _send('GET', '/products',
        query: (category != null && category != 'Semua') ? {'category': category} : null,
        auth: false,
        timeout: const Duration(seconds: 10));
    if (!r.ok || r.data is! List) return null;
    return (r.data as List).map((e) => MenuItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Info kios utama dari server: {machine_code, machine_name, location, is_online}.
  static Future<Map<String, dynamic>?> getPrimaryMachine() async {
    final r = await _send('GET', '/machines/primary', auth: false, timeout: const Duration(seconds: 8));
    return r.ok ? r.dataMap : null;
  }

  /// Kontak bantuan dari server: nomor WhatsApp operator, status online, draf pesan, email.
  /// [order] & [location] dipakai server menyusun draf pesan WhatsApp.
  static Future<Map<String, dynamic>?> getSupport({String? order, String? location}) async {
    final q = <String, String>{
      if (order != null && order.isNotEmpty && order != '-') 'order': order,
      if (location != null && location.trim().isNotEmpty && location.trim() != '-') 'location': location.trim(),
    };
    final r = await _send('GET', '/support', query: q.isEmpty ? null : q, auth: false, timeout: const Duration(seconds: 8));
    return r.ok ? r.dataMap : null;
  }

  static Future<List<Map<String, dynamic>>> getSplashCarousel() async {
    final r = await _send('GET', '/splash/carousel', auth: false);
    if (!r.ok || r.data is! List) return [];
    return (r.data as List).whereType<Map<String, dynamic>>().toList();
  }

  // ============================================================ AUTH + OTP
  static Future<Map<String, dynamic>> register({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    final r = await _send('POST', '/auth/register',
        body: {'name': name, 'phone': phone, 'email': email, 'password': password}, auth: false);
    return r.toLegacy();
  }

  static Future<Map<String, dynamic>> sendOtp({required String phone, String action = 'register'}) async {
    final r = await _send('POST', '/auth/otp/send', body: {'phone': phone, 'action': action}, auth: false);
    return r.toLegacy();
  }

  static Future<Map<String, dynamic>> verifyOtp({
    required String phone,
    required String otpCode,
    String action = 'register',
  }) async {
    final r = await _send('POST', '/auth/otp/verify',
        body: {'phone': phone, 'otp_code': otpCode, 'action': action}, auth: false);
    await _storeTokenFrom(r);
    return r.toLegacy();
  }

  static Future<Map<String, dynamic>> login({required String phone, required String password}) async {
    final r = await _send('POST', '/auth/login', body: {'phone': phone, 'password': password}, auth: false);
    await _storeTokenFrom(r);
    return r.toLegacy();
  }

  /// Akun Google: kirim OTP WhatsApp ke nomor yang ingin ditautkan.
  /// Memakai token login yang sudah ada (pengguna sudah masuk lewat Google).
  static Future<Map<String, dynamic>> requestPhoneOtp({required String phone}) async {
    final r = await _send('POST', '/user/phone/otp', body: {'phone': phone}, timeout: const Duration(seconds: 20));
    return r.toLegacy();
  }

  /// Akun Google: verifikasi OTP lalu simpan nomor. [password] opsional (min. 8 karakter):
  /// bila diisi, akun juga bisa masuk dengan nomor WhatsApp + kata sandi.
  static Future<Map<String, dynamic>> verifyPhone({
    required String phone,
    required String otpCode,
    String? password,
  }) async {
    final r = await _send('POST', '/user/phone/verify',
        body: {
          'phone': phone,
          'otp_code': otpCode,
          if (password != null && password.isNotEmpty) 'password': password,
        },
        timeout: const Duration(seconds: 20));
    return r.toLegacy();
  }

  /// Daftar / masuk dengan Google: kirim ID Token, server memverifikasi lalu menerbitkan token login.
  static Future<Map<String, dynamic>> googleLogin({required String idToken}) async {
    final r = await _send('POST', '/auth/google',
        body: {'id_token': idToken}, auth: false, timeout: const Duration(seconds: 20));
    await _storeTokenFrom(r);
    return r.toLegacy();
  }

  static Future<Map<String, dynamic>> operatorLogin({required String phone, required String password}) async {
    final r = await _send('POST', '/operator/login', body: {'phone': phone, 'password': password}, auth: false);
    await _storeTokenFrom(r);
    return r.toLegacy();
  }

  /// Cabut token di server lalu hapus token lokal. Selalu menghapus token lokal.
  static Future<void> logout({bool operator = false}) async {
    try {
      await _send('POST', operator ? '/operator/logout' : '/auth/logout', timeout: const Duration(seconds: 5));
    } finally {
      await clearToken();
    }
  }

  static Future<Map<String, dynamic>> forgotPassword({required String phone}) async {
    final r = await _send('POST', '/auth/forgot-password', body: {'phone': phone}, auth: false);
    return r.toLegacy();
  }

  static Future<Map<String, dynamic>> resetPassword({
    required String phone,
    required String otpCode,
    required String password,
  }) async {
    final r = await _send('POST', '/auth/reset-password',
        body: {
          'phone': phone,
          'otp_code': otpCode,
          'password': password,
          'password_confirmation': password,
        },
        auth: false);
    return r.toLegacy();
  }

  // ========================================================== PROFIL USER
  static Future<UserProfile?> getUserProfile() async {
    final r = await _send('GET', '/user/profile', timeout: const Duration(seconds: 8));
    if (!r.ok || r.data is! Map<String, dynamic>) return null;
    return UserProfile.fromJson(r.dataMap);
  }

  /// Nomor WhatsApp tidak diubah dari sini (identitas terverifikasi).
  /// [photo] = foto baru; [removePhoto] = hapus foto lama (kembali ke inisial).
  static Future<ApiResult> updateUserProfile({
    required String name,
    required String email,
    Uint8List? photo,
    bool removePhoto = false,
  }) {
    return _multipart(
      '/user/profile',
      {
        'name': name,
        'email': email,
        if (removePhoto && photo == null) 'remove_avatar': '1',
      },
      file: photo,
      fileField: 'avatar',
      fileName: 'avatar.jpg',
    );
  }

  // ===================================================== CHECKOUT & ORDER
  static Future<Map<String, dynamic>> checkout({required int productId, int quantity = 1}) async {
    final r = await _send('POST', '/transactions', body: {
      'items': [
        {'product_id': productId, 'quantity': quantity}
      ],
    });
    // Checkout sebagai tamu: simpan token agar status pesanan ini bisa dipantau.
    final guestToken = r.dataMap['guest_token'];
    if (r.ok && guestToken is String && guestToken.isNotEmpty) _guestToken = guestToken;
    return r.toLegacy();
  }

  static Future<List<OrderModel>?> getOrderHistory({String filter = 'Semua', String? query}) async {
    final q = <String, String>{'filter': filter};
    if (query != null && query.trim().isNotEmpty) q['q'] = query.trim();
    final r = await _send('GET', '/orders/history', query: q, timeout: const Duration(seconds: 10));
    if (!r.ok || r.data is! List) return null;
    return (r.data as List).map((e) => OrderModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<OrderModel?> getActiveOrder() async {
    final r = await _send('GET', '/orders/active', timeout: const Duration(seconds: 8));
    if (!r.ok || r.data is! Map<String, dynamic>) return null;
    return OrderModel.fromJson(r.dataMap);
  }

  static Future<OrderModel?> getOrder(String orderCode) async {
    final r = await _send('GET', '/transactions/${Uri.encodeComponent(orderCode)}');
    if (!r.ok || r.data is! Map<String, dynamic>) return null;
    return OrderModel.fromJson(r.dataMap);
  }

  /// Status pembayaran + proses mesin. Kosong ({}) bila gagal.
  static Future<Map<String, dynamic>> getProcessStatus(String orderCode) async {
    final r = await _send('GET', '/transactions/${Uri.encodeComponent(orderCode)}/process-status',
        timeout: const Duration(seconds: 8));
    return r.ok ? r.dataMap : <String, dynamic>{};
  }

  /// Hanya berfungsi di server non-production (mode QR simulasi).
  static Future<ApiResult> simulatePayment(String orderCode) =>
      _send('POST', '/payments/simulate-success/${Uri.encodeComponent(orderCode)}');

  /// Pelanggan menekan SELESAI: server menandai pesanan selesai sehingga tidak muncul lagi.
  static Future<ApiResult> acknowledgeOrder(String orderCode) =>
      _send('POST', '/transactions/${Uri.encodeComponent(orderCode)}/acknowledge');

  /// Batalkan pesanan yang belum dibayar (melepas stok yang dicadangkan).
  static Future<ApiResult> cancelOrder(String orderCode) =>
      _send('POST', '/transactions/${Uri.encodeComponent(orderCode)}/cancel');

  /// Kirim e-struk ke email lewat server (SMTP).
  /// Catatan: path ini perlu sama dengan route di Laravel (routes/api/customer.php).
  static Future<ApiResult> emailReceipt({
    required String orderCode,
    required String email,
  }) =>
      _send(
        'POST',
        '/transactions/${Uri.encodeComponent(orderCode)}/email-receipt',
        body: {'email': email},
        timeout: const Duration(seconds: 30), // SMTP lebih lambat dari API biasa
      );

  // ========================================================== OPERATOR
  static Future<Map<String, dynamic>> getOperatorProfile() async {
    final r = await _send('GET', '/operator/profile');
    return r.ok ? r.dataMap : <String, dynamic>{};
  }

  /// Operator hanya boleh mengganti foto profil; data akun dikelola developer.
  /// [photo] = foto baru; [removePhoto] = hapus foto lama (kembali ke foto bawaan).
  static Future<ApiResult> updateOperatorAvatar({
    Uint8List? photo,
    bool removePhoto = false,
  }) =>
      _multipart(
        '/operator/profile/avatar',
        {
          if (removePhoto && photo == null) 'remove_avatar': '1',
        },
        file: photo,
        fileField: 'avatar',
        fileName: 'avatar.jpg',
      );

  static Future<ApiResult> changeOperatorPassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      _send(
        'POST',
        '/operator/password',
        body: {
          'current_password': currentPassword,
          'new_password': newPassword,
        },
      );

  static Future<Map<String, dynamic>?> getOperatorDashboard() async {
    final r = await _send('GET', '/dashboard/operator');
    return r.ok ? r.dataMap : null;
  }

  static Future<Map<String, dynamic>?> getOperatorInventory() async {
    final r = await _send('GET', '/operator/inventory');
    return r.ok ? r.dataMap : null;
  }

  static Future<Map<String, dynamic>?> getOperatorRevenue() async {
    final r = await _send('GET', '/operator/revenue');
    return r.ok ? r.dataMap : null;
  }

  static Future<List<Map<String, dynamic>>?> getOperatorAlerts() async {
    final r = await _send('GET', '/operator/alerts');
    if (!r.ok || r.data is! List) return null;
    return (r.data as List).whereType<Map<String, dynamic>>().toList();
  }

  /// Notifikasi operasional tersimpan (KF10): termasuk yang tertunda saat operator belum login.
  /// Isi: {unread_count, notifications: [...]}.
  static Future<Map<String, dynamic>?> getOperatorNotifications() async {
    final r = await _send('GET', '/operator/notifications');
    return r.ok ? r.dataMap : null;
  }

  /// Data pop-up "Stok Kritis!": {count, machine, detected_at, detected_at_label, slots}.
  /// null = gagal memuat.
  static Future<Map<String, dynamic>?> getOperatorCritical() async {
    final r = await _send('GET', '/operator/notifications/critical');
    return r.ok ? r.dataMap : null;
  }

  /// Tombol "Tunda 15 Menit": sembunyikan peringatan stok untuk sementara.
  static Future<ApiResult> snoozeOperatorNotifications({int minutes = 15}) =>
      _send('POST', '/operator/notifications/snooze', body: {'minutes': minutes});

  static Future<ApiResult> markOperatorNotificationRead(int id) =>
      _send('POST', '/operator/notifications/$id/read');

  static Future<ApiResult> markAllOperatorNotificationsRead() =>
      _send('POST', '/operator/notifications/read-all');

  /// Ekspor laporan keuangan (KF06). [period]: today|week|month|year, [format]: xlsx|csv.
  static Future<ExportFile> downloadRevenueExport({required String period, String format = 'xlsx'}) async {
    try {
      final base = await getBaseUrl();
      final uri = Uri.parse('$base/operator/revenue/export')
          .replace(queryParameters: {'period': period, 'format': format});
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 40));

      if (res.statusCode < 200 || res.statusCode >= 300) {
        String message = 'Gagal mengekspor laporan (${res.statusCode}).';
        try {
          final json = jsonDecode(res.body);
          if (json is Map && json['message'] != null) message = json['message'].toString();
        } catch (_) {}
        return ExportFile.failed(message);
      }

      // Nama berkas dari header Content-Disposition (server menyusunnya dari periode & waktu).
      var fileName = 'laporan-keuangan-hotpay-$period.$format';
      final disposition = res.headers['content-disposition'] ?? '';
      final match = RegExp(r'filename="?([^";]+)"?').firstMatch(disposition);
      if (match != null) fileName = match.group(1)!;

      return ExportFile(bytes: res.bodyBytes, fileName: fileName);
    } on SocketException {
      return ExportFile.failed('Tidak dapat terhubung ke server.');
    } catch (e) {
      debugPrint('Export error: $e');
      return ExportFile.failed('Ekspor gagal atau server tidak merespons. Coba lagi.');
    }
  }

  /// Pemantauan transaksi (KF06). [status]: pending|paid|processing|completed|failed|cancelled|expired.
  /// Isi: {summary, orders, meta}.
  static Future<Map<String, dynamic>?> getOperatorOrders({String? status, String? query, String? from, String? to, int page = 1}) async {
    final q = <String, String>{
      'per_page': '30',
      'page': '$page',
      if (status != null && status.isNotEmpty) 'status': status,
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      'from': ?from,
      'to': ?to,
    };
    final r = await _send('GET', '/operator/orders', query: q);
    return r.ok ? r.dataMap : null;
  }

  /// Kendali manual proses mesin: retry | ready | complete | fail (fail wajib [reason]).
  static Future<ApiResult> operatorOrderControl({required String orderCode, required String action, String? reason}) =>
      _send('POST', '/operator/orders/$orderCode/process', body: {'action': action, if (reason != null && reason.isNotEmpty) 'reason': reason});

  static Future<List<Map<String, dynamic>>> getOperatorSlots() async {
    final r = await _send('GET', '/operator/slots');
    if (!r.ok || r.data is! List) return [];
    return (r.data as List).whereType<Map<String, dynamic>>().toList();
  }

  static Future<ApiResult> operatorRestock({required int slotId, required int addedQty}) =>
      _send('POST', '/operator/restock', body: {'slot_id': slotId, 'added_qty': addedQty});

  static Future<ApiResult> operatorAddProduct({
    required Map<String, String> fields,
    Uint8List? image,
  }) =>
      _multipart('/operator/product/add', fields, file: image, fileField: 'image', fileName: 'menu.jpg');

  static Future<ApiResult> operatorUpdateProduct({
    required int productId,
    required Map<String, String> fields,
    Uint8List? image,
  }) =>
      _multipart('/operator/product/update/$productId', fields, file: image, fileField: 'image', fileName: 'menu.jpg');

  // ---- Target pendapatan (garis target di grafik), diatur operator ----
  static Future<Map<String, int>?> getOperatorTargets() async {
    final r = await _send('GET', '/operator/settings/targets');
    if (!r.ok) return null;
    final m = r.dataMap;
    int v(String k) => (m[k] as num?)?.toInt() ?? 0;
    return {'daily': v('daily'), 'weekly': v('weekly'), 'monthly': v('monthly')};
  }

  /// Nilai 0 = target disembunyikan dari grafik.
  static Future<ApiResult> updateOperatorTargets({required int daily, required int weekly, required int monthly}) =>
      _send('PUT', '/operator/settings/targets', body: {'daily': daily, 'weekly': weekly, 'monthly': monthly});

  // ---- Draf menu (tersimpan di server, belum aktif / belum memakai slot) ----
  static Future<List<Map<String, dynamic>>> operatorGetDrafts() async {
    final r = await _send('GET', '/operator/drafts');
    if (!r.ok || r.data is! List) return [];
    return (r.data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// [draftId] null = draf baru, selain itu memperbarui draf yang ada.
  static Future<ApiResult> operatorSaveDraft({int? draftId, required Map<String, String> fields, Uint8List? image}) =>
      _multipart(draftId == null ? '/operator/drafts' : '/operator/drafts/$draftId', fields, file: image, fileField: 'image', fileName: 'draf.jpg');

  static Future<ApiResult> operatorDeleteDraft(int draftId) => _send('DELETE', '/operator/drafts/$draftId');

  /// Jadikan draf sebagai menu utama. [fields] menimpa isi draf; boleh kosong untuk memakai isi draf apa adanya.
  static Future<ApiResult> operatorPublishDraft({required int draftId, Map<String, String> fields = const {}, Uint8List? image}) =>
      _multipart('/operator/drafts/$draftId/publish', fields, file: image, fileField: 'image', fileName: 'menu.jpg');

  /// Hapus menu (atau nonaktifkan bila sudah punya riwayat transaksi — diputuskan server).
  static Future<ApiResult> operatorDeleteProduct({required int productId}) =>
      _send('DELETE', '/operator/product/$productId');
}

/// Hasil unduhan ekspor laporan.
class ExportFile {
  final Uint8List? bytes;
  final String fileName;
  final String? error;

  const ExportFile({required this.bytes, required this.fileName}) : error = null;
  const ExportFile.failed(String this.error)
      : bytes = null,
        fileName = '';

  bool get ok => bytes != null;
}