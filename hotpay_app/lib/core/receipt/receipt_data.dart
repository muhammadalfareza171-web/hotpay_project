import '../../models/menu_item.dart';
import '../../models/order_model.dart';
import '../utils/currency_formatter.dart';
import '../utils/order_session.dart';

/// Satu baris menu di struk.
class ReceiptLine {
  final String name;
  final int quantity;
  final int unitPrice;
  final int total;
  final String imageUrl;

  const ReceiptLine({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.total,
    this.imageUrl = '',
  });
}

/// Data struk yang dipakai tampilan layar, PDF, dan gambar. Satu sumber supaya
/// ketiganya selalu sama persis. Semua nilai berasal dari transaksi di server.
class ReceiptData {
  final String orderLabel; // mis. #AB12CD
  final String orderCode; // mis. TRX-20261203-AB12CD
  final String time;
  final String kiosk;
  final String location;
  final String slot;
  final String method;
  final String reference;
  final String statusLabel;
  final List<ReceiptLine> lines;
  final int total;
  final String portion; // '' bila tidak diketahui
  final String temperature;

  /// true bila pembayaran mock / sandbox (bukan uang nyata) -> struk ditandai SIMULASI.
  final bool isSimulation;
  final String environment; // mock | sandbox | production

  const ReceiptData({
    required this.orderLabel,
    required this.orderCode,
    required this.time,
    required this.kiosk,
    required this.location,
    required this.slot,
    required this.method,
    required this.reference,
    required this.statusLabel,
    required this.lines,
    required this.total,
    this.portion = '',
    this.temperature = '85°C',
    this.isSimulation = false,
    this.environment = 'production',
  });

  /// Judul struk: resmi hanya untuk production.
  String get titleLabel => isSimulation ? 'STRUK SIMULASI' : 'E-Struk HotPay';

  /// Keterangan mode, mis. "Mode Sandbox (bukan uang nyata)".
  String get modeNote =>
      environment == 'mock' ? 'Mode Simulasi Lokal (bukan uang nyata)' : 'Mode Sandbox (bukan uang nyata)';

  int get totalPortions => lines.fold(0, (sum, l) => sum + l.quantity);

  String get totalText => CurrencyFormatter.format(total);

  /// Nama berkas tanpa ekstensi, mis. E-Struk-HotPay-AB12CD
  String get fileBaseName {
    final id = orderLabel.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    return 'E-Struk-HotPay-${id.isEmpty ? 'Pesanan' : id}';
  }

  String _body({required bool bold}) {
    String b(String t) => bold ? '*$t*' : t;
    final menu = lines
        .map((l) => '- ${l.name} x${l.quantity} = ${CurrencyFormatter.format(l.total)}')
        .join('\n');
    final where = location == '-' ? kiosk : '$kiosk, $location';
    return '${b(isSimulation ? 'STRUK SIMULASI - $modeNote' : 'E-Struk HotPay')} $orderLabel\n'
        '$time\n'
        '$where${slot == '-' ? '' : ' (Dispenser $slot)'}\n'
        '\n'
        '${b('Menu')}\n'
        '$menu\n'
        '\n'
        '${b('Total: $totalText')} ($method, LUNAS)\n'
        '${reference == '-' ? '' : 'Ref. Pembayaran: $reference\n'}'
        '\n'
        'Terima kasih telah memesan di HotPay.';
  }

  /// Teks untuk WhatsApp (tebal dengan *...*).
  String get whatsappText => _body(bold: true);

  /// Teks polos untuk badan email.
  String get emailBody => _body(bold: false);

  /// Ringkasan teks untuk dibagikan lewat menu bagikan sistem.
  String get shareText => whatsappText;

  static String _clean(String? v) =>
      (v == null || v.trim().isEmpty) ? '-' : v.trim();

  static String _statusLabel(OrderStatus s) {
    switch (s) {
      case OrderStatus.cooking:
        return 'SEDANG DISIAPKAN';
      case OrderStatus.ready:
        return 'SIAP DIAMBIL';
      case OrderStatus.completed:
        return 'SELESAI';
      case OrderStatus.cancelled:
        return 'DIBATALKAN';
      case OrderStatus.pendingPayment:
        return 'MENUNGGU PEMBAYARAN';
    }
  }

  factory ReceiptData.fromOrder(OrderModel o) {
    final lines = o.items
        .map((l) => ReceiptLine(
              name: _clean(l.item.name),
              quantity: l.quantity,
              unitPrice: l.item.price,
              total: l.totalPrice,
              imageUrl: l.item.photo,
            ))
        .toList();
    final sum = lines.fold<int>(0, (a, l) => a + l.total);
    final first = o.items.isEmpty ? null : o.items.first.item;
    final portion = first?.portionWeight ?? '';
    final temp = first?.temperature ?? '';

    return ReceiptData(
      orderLabel: _clean(o.orderId),
      orderCode: o.orderCode,
      time: _clean(o.paidTime ?? o.orderTime),
      kiosk: _clean(o.kioskName),
      location: _clean(o.kioskLocation),
      slot: _clean(o.dispenserSlot),
      method: _clean(o.paymentMethod) == '-' ? 'QRIS' : _clean(o.paymentMethod),
      reference: _clean(o.rrnTid),
      statusLabel: _statusLabel(o.status),
      lines: lines,
      total: o.totalAmount > 0 ? o.totalAmount : sum,
      portion: (portion.isEmpty || portion == '-') ? '' : portion,
      temperature: (temp.isEmpty || temp == '-') ? '85°C' : temp,
      isSimulation: o.isSimulation,
      environment: o.paymentEnvironment,
    );
  }

  /// Cadangan bila data pesanan dari server belum ada (jarang): pakai menu + sesi berjalan.
  factory ReceiptData.fromItem(MenuItem item) {
    final qty = OrderSession.quantity < 1 ? 1 : OrderSession.quantity;
    final total = item.price * qty;
    return ReceiptData(
      orderLabel: OrderSession.orderLabel,
      orderCode: OrderSession.orderCode,
      time: OrderSession.orderTime,
      kiosk: OrderSession.kiosk,
      location: OrderSession.location,
      slot: OrderSession.slot,
      method: OrderSession.paymentMethod == '-' ? 'QRIS' : OrderSession.paymentMethod,
      reference: OrderSession.rrn,
      statusLabel: 'SEDANG DISIAPKAN',
      lines: [
        ReceiptLine(
          name: _clean(item.name),
          quantity: qty,
          unitPrice: item.price,
          total: total,
          imageUrl: item.photo,
        ),
      ],
      total: total,
      portion: (item.portionWeight.isEmpty || item.portionWeight == '-') ? '' : item.portionWeight,
      temperature: (item.temperature.isEmpty || item.temperature == '-') ? '85°C' : item.temperature,
    );
  }
}
