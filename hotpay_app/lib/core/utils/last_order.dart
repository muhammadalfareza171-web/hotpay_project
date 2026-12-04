import '../../models/order_model.dart';

/// Pesanan terakhir yang dibuka/dibayar. Diisi dari database (GET /transactions/{kode})
/// dan dipakai oleh layar struk, pesanan selesai, dan dialog sukses.
class LastOrder {
  LastOrder._();

  static OrderModel? current;
}
