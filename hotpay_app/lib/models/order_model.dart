import 'menu_item.dart';

enum OrderStatus {
  pendingPayment,
  cooking,
  ready,
  completed,
  cancelled,
}

class OrderItem {
  final MenuItem item;
  final int quantity;

  const OrderItem({required this.item, this.quantity = 1});

  int get totalPrice => item.price * quantity;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    final raw = json['item'];
    return OrderItem(
      item: raw is Map<String, dynamic>
          ? MenuItem.fromJson(raw)
          : const MenuItem(
              id: '',
              name: 'Menu HotPay',
              category: '',
              description: '',
              fullDescription: '',
              price: 0,
              availablePortions: 0,
              rating: 0,
              imageAsset: '',
            ),
      quantity: (json['quantity'] is num) ? (json['quantity'] as num).toInt() : 1,
    );
  }
}

/// Pesanan dari database (tabel transactions). Semua nilai dikirim server.
class OrderModel {
  final String orderId; // label pendek untuk tampilan, mis. #AB12CD
  final String orderCode; // kode unik lengkap, dipakai untuk API
  final List<OrderItem> items;
  final int totalAmount;
  final String orderTime;
  final String kioskName;
  final String kioskLocation;
  final String dispenserSlot;
  final String paymentMethod;
  final String rrnTid;
  final OrderStatus status;
  final String? completedTime;
  final String? paidTime;

  /// mock | sandbox | production. Struk resmi hanya untuk production.
  final String paymentEnvironment;

  /// true bila pembayaran BUKAN uang nyata (mock / sandbox).
  final bool isSimulation;

  const OrderModel({
    required this.orderId,
    required this.orderCode,
    required this.items,
    required this.totalAmount,
    required this.orderTime,
    this.kioskName = '-',
    this.kioskLocation = '-',
    this.dispenserSlot = '-',
    this.paymentMethod = '-',
    this.rrnTid = '-',
    this.status = OrderStatus.completed,
    this.completedTime,
    this.paidTime,
    this.paymentEnvironment = 'production',
    this.isSimulation = false,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    OrderStatus parsed;
    switch (json['status']?.toString()) {
      case 'pendingPayment':
        parsed = OrderStatus.pendingPayment;
        break;
      case 'cooking':
        parsed = OrderStatus.cooking;
        break;
      case 'ready':
        parsed = OrderStatus.ready;
        break;
      case 'cancelled':
        parsed = OrderStatus.cancelled;
        break;
      default:
        parsed = OrderStatus.completed;
    }

    String text(String key) {
      final v = json[key]?.toString();
      return (v == null || v.isEmpty) ? '-' : v;
    }

    return OrderModel(
      orderId: text('orderId'),
      orderCode: json['orderCode']?.toString() ?? '',
      items: (json['items'] is List)
          ? (json['items'] as List).whereType<Map<String, dynamic>>().map(OrderItem.fromJson).toList()
          : <OrderItem>[],
      totalAmount: (json['totalAmount'] is num)
          ? (json['totalAmount'] as num).toInt()
          : int.tryParse(json['totalAmount']?.toString() ?? '0') ?? 0,
      orderTime: text('orderTime'),
      kioskName: text('kioskName'),
      kioskLocation: text('kioskLocation'),
      dispenserSlot: text('dispenserSlot'),
      paymentMethod: text('paymentMethod'),
      rrnTid: text('rrnTid'),
      status: parsed,
      completedTime: json['completedTime']?.toString(),
      paidTime: json['paidTime']?.toString(),
      paymentEnvironment: json['paymentEnvironment']?.toString() ?? 'production',
      isSimulation: json['isSimulation'] == true,
    );
  }
}
