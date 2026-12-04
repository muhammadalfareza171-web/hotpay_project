import 'package:flutter/foundation.dart';
import '../../models/menu_item.dart';

/// Data pesanan yang sedang diproses mesin.
class ActiveOrderData {
  final MenuItem item;
  final DateTime startedAt;

  const ActiveOrderData({required this.item, required this.startedAt});
}

/// Menyimpan pesanan aktif (yang sedang dimasak).
///
/// - `ActiveOrder.start(item)` dipanggil saat pembayaran berhasil.
/// - `ActiveOrder.clear()` dipanggil saat pengguna menekan "SELESAI"
///   di halaman Pesanan Selesai.
/// - Halaman Pesanan mendengarkan [current] sehingga otomatis berganti antara
///   tampilan "belum ada pesanan" dan tampilan "sedang disiapkan".
class ActiveOrder {
  ActiveOrder._();

  static final ValueNotifier<ActiveOrderData?> current =
      ValueNotifier<ActiveOrderData?>(null);

  static bool get isActive => current.value != null;

  static void start(MenuItem item) {
    current.value = ActiveOrderData(item: item, startedAt: DateTime.now());
  }

  static void clear() {
    current.value = null;
  }

  // Kode pesanan yang sudah ditutup pengguna lewat tombol SELESAI. Mencegah pesanan yang
  // sama dibuka lagi dari server (mis. status di server belum sempat berubah jadi selesai).
  static final Set<String> _dismissed = <String>{};

  static void markDismissed(String orderCode) {
    if (orderCode.isNotEmpty) _dismissed.add(orderCode);
  }

  static bool isDismissed(String orderCode) => _dismissed.contains(orderCode);
}