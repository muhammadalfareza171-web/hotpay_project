import '../../models/menu_item.dart';
import '../../models/order_model.dart';

/// Data pesanan yang sedang berjalan selama alur:
/// Detail Menu -> Konfirmasi -> QRIS -> Berhasil -> Diproses -> Selesai -> E-Struk.
/// Nilai transaksi (kode, waktu, kios, RRN) berasal dari server (OrderModel), bukan teks tetap.
class OrderSession {
  OrderSession._();

  /// Jumlah porsi yang dipilih di halaman detail menu.
  static int quantity = 1;

  /// Kode unik pesanan dari server (mis. TRX-20261122-AB12CD).
  static String orderCode = '';

  /// Detail pesanan terbaru dari server (diisi setelah checkout / pembayaran).
  static OrderModel? order;

  /// Info kios dari server (GET /machines/primary).
  static String kioskName = '';
  static String kioskLocation = '';

  static int totalFor(MenuItem item) => item.price * quantity;

  static String get orderLabel {
    final o = order;
    if (o != null && o.orderId != '-') return o.orderId;
    if (orderCode.isEmpty) return '-';
    return '#${orderCode.length > 6 ? orderCode.substring(orderCode.length - 6) : orderCode}';
  }

  static MenuItem? get firstItem => (order != null && order!.items.isNotEmpty) ? order!.items.first.item : null;
  static String get completedTime => order?.completedTime ?? order?.orderTime ?? '-';
  static String get orderTime => order?.orderTime ?? '-';
  static String get kiosk => order?.kioskName != null && order!.kioskName != '-' ? order!.kioskName : (kioskName.isEmpty ? '-' : kioskName);
  static String get location => order?.kioskLocation != null && order!.kioskLocation != '-' ? order!.kioskLocation : (kioskLocation.isEmpty ? '-' : kioskLocation);
  static String get slot => order?.dispenserSlot ?? '-';
  static String get paymentMethod => order?.paymentMethod ?? '-';
  static String get rrn => order?.rrnTid ?? '-';

  /// Panggil saat pesanan selesai agar pesanan berikutnya mulai dari awal.
  static void reset() {
    quantity = 1;
    orderCode = '';
    order = null;
  }
}
