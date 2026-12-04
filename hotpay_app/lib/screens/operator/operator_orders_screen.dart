import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/services/api_service.dart';

/// Pemantauan transaksi & status pembayaran (KF06). Data langsung dari server.
class OperatorOrdersScreen extends StatefulWidget {
  const OperatorOrdersScreen({super.key});

  @override
  State<OperatorOrdersScreen> createState() => _OperatorOrdersScreenState();
}

class _OperatorOrdersScreenState extends State<OperatorOrdersScreen> {
  static const _filters = <(String, String?)>[
    ('Semua', null),
    ('Dibayar', 'paid'),
    ('Diproses', 'processing'),
    ('Selesai', 'completed'),
    ('Menunggu', 'pending'),
    ('Gagal', 'failed'),
    ('Batal', 'cancelled'),
    ('Kedaluwarsa', 'expired'),
  ];

  final _search = TextEditingController();
  Timer? _debounce;
  String? _status;
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final data = await ApiService.getOperatorOrders(status: _status, query: _search.text);
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  List<Map<String, dynamic>> get _orders => ((_data?['orders'] as List?) ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  Map<String, dynamic> get _summary =>
      _data?['summary'] is Map ? Map<String, dynamic>.from(_data!['summary'] as Map) : <String, dynamic>{};

  String _rp(num v) {
    final digits = v.round().abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
      buf.write(digits[i]);
    }
    return 'Rp$buf';
  }

  String _when(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '-';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
  }

  (String, Color) _statusStyle(String status) {
    switch (status) {
      case 'paid':
        return ('Dibayar', const Color(0xFF2E7D32));
      case 'processing':
        return ('Diproses', const Color(0xFF1565C0));
      case 'completed':
        return ('Selesai', const Color(0xFF2E7D32));
      case 'pending':
        return ('Menunggu Bayar', const Color(0xFFEF6C00));
      case 'failed':
        return ('Gagal', const Color(0xFFC62828));
      case 'cancelled':
        return ('Dibatalkan', const Color(0xFF6D4C41));
      case 'expired':
        return ('Kedaluwarsa', const Color(0xFF757575));
      default:
        return (status, Colors.black54);
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders;
    final s = _summary;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F5FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF1E1E2C),
        title: const Text('Pemantauan Transaksi', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Row(
              children: [
                _statTile('Total', '${s['total_orders'] ?? 0}', const Color(0xFF1E1E2C)),
                const SizedBox(width: 10),
                _statTile('Dibayar', '${s['paid_orders'] ?? 0}', const Color(0xFF2E7D32)),
                const SizedBox(width: 10),
                _statTile('Menunggu', '${s['pending_orders'] ?? 0}', const Color(0xFFEF6C00)),
                const SizedBox(width: 10),
                _statTile('Gagal', '${s['failed_orders'] ?? 0}', const Color(0xFFC62828)),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Pendapatan (sesuai filter)', style: TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600)),
                  Text(_rp((s['total_revenue'] as num?) ?? 0), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFFD84315))),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 450), _load);
              },
              decoration: InputDecoration(
                hintText: 'Cari kode pesanan, nama/nomor pelanggan, atau menu',
                hintStyle: const TextStyle(fontSize: 12.5),
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _filters.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final (label, value) = _filters[i];
                  final selected = _status == value;
                  return ChoiceChip(
                    label: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : Colors.black87)),
                    selected: selected,
                    selectedColor: const Color(0xFFFF6B00),
                    backgroundColor: Colors.white,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() => _status = value);
                      _load();
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()))
            else if (_data == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Column(
                    children: [
                      const Text('Transaksi tidak dapat dimuat.', style: TextStyle(color: Colors.black54)),
                      const SizedBox(height: 8),
                      OutlinedButton(onPressed: _load, child: const Text('Coba Lagi')),
                    ],
                  ),
                ),
              )
            else if (orders.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: Text('Tidak ada transaksi yang cocok.', style: TextStyle(color: Colors.black54))),
              )
            else
              ...orders.map(_orderCard),
          ],
        ),
      ),
    );
  }

  Widget _statTile(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: color)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 10.5, color: Colors.black54, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _orderCard(Map<String, dynamic> o) {
    final (statusLabel, statusColor) = _statusStyle(o['status']?.toString() ?? '');
    final items = ((o['items'] as List?) ?? const [])
        .whereType<Map>()
        .map((i) => '${i['product'] ?? 'Menu'} x${i['quantity'] ?? 1}')
        .join(', ');
    final customer = o['customer'] is Map ? Map<String, dynamic>.from(o['customer'] as Map) : <String, dynamic>{};
    final payStatus = o['payment_status']?.toString() ?? 'pending';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(o['order_code']?.toString() ?? '-', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1E1E2C))),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Text(statusLabel, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(items.isEmpty ? '-' : items, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            '${customer['name'] ?? 'Tamu'}${(customer['phone'] ?? '').toString().isEmpty ? '' : ' • ${customer['phone']}'}',
            style: const TextStyle(fontSize: 11.5, color: Colors.black54),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_when((o['paid_at'] ?? o['created_at'])?.toString()), style: const TextStyle(fontSize: 11, color: Colors.black45)),
              Text(_rp((o['total_amount'] as num?) ?? 0), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFFD84315))),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Pembayaran: ${o['payment_method'] ?? 'QRIS'} • ${payStatus.toUpperCase()}'
            '${(o['payment_reference'] ?? '').toString().isEmpty ? '' : ' • Ref ${o['payment_reference']}'}',
            style: const TextStyle(fontSize: 10.5, color: Colors.black45),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
