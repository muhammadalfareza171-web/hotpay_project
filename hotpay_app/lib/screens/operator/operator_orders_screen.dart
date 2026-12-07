import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/operator_theme.dart';
import 'widgets/op_reveal.dart';
import 'widgets/operator_chrome.dart';

/// Pemantauan transaksi & status pembayaran (KF06). Data langsung dari server.
class OperatorOrdersScreen extends StatefulWidget {
  const OperatorOrdersScreen({super.key});

  @override
  State<OperatorOrdersScreen> createState() => _OperatorOrdersScreenState();
}

/// Gaya tampilan satu status pesanan.
class _St {
  final String label;
  final Color fg;
  final Color bg;
  final IconData icon;
  const _St(this.label, this.fg, this.bg, this.icon);
}

class _OperatorOrdersScreenState extends State<OperatorOrdersScreen> with SingleTickerProviderStateMixin {
  static const _filters = <(String, String?, IconData)>[
    ('Semua', null, Icons.apps_rounded),
    ('Dibayar', 'paid', Icons.verified_outlined),
    ('Diproses', 'processing', Icons.local_fire_department_outlined),
    ('Selesai', 'completed', Icons.check_circle_outline_rounded),
    ('Menunggu', 'pending', Icons.hourglass_bottom_rounded),
    ('Gagal', 'failed', Icons.error_outline_rounded),
    ('Batal', 'cancelled', Icons.block_rounded),
    ('Kedaluwarsa', 'expired', Icons.timer_off_outlined),
  ];

  static const _ranges = <(String, String)>[
    ('Semua', 'all'),
    ('Hari Ini', 'today'),
    ('7 Hari', '7d'),
    ('Bulan Ini', 'month'),
  ];

  static const _days = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

  final _search = TextEditingController();
  Timer? _debounce;
  Timer? _auto;
  String? _status;
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _busy = false; // sedang memuat (termasuk pembaruan otomatis) -> ikon refresh berputar
  bool _loadingMore = false;
  String _range = 'all';
  int _page = 1;
  int _lastPage = 1;
  DateTime? _updatedAt;
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));

  @override
  void initState() {
    super.initState();
    _load();
    // Segarkan diam-diam tiap 30 detik agar status pembayaran selalu terbaru.
    _auto = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && !_loading) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _auto?.cancel();
    _search.dispose();
    _spin.dispose();
    super.dispose();
  }

  /// Rentang tanggal (yyyy-MM-dd) sesuai chip periode; null = semua waktu.
  (String?, String?) _rangeDates() {
    final now = DateTime.now();
    String f(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
    switch (_range) {
      case 'today':
        return (f(now), f(now));
      case '7d':
        return (f(now.subtract(const Duration(days: 6))), f(now));
      case 'month':
        return (f(DateTime(now.year, now.month, 1)), f(now));
      default:
        return (null, null);
    }
  }

  void _setBusy(bool v) {
    if (!mounted) return;
    setState(() => _busy = v);
    if (v) {
      _spin.repeat();
    } else {
      // selesaikan putaran terakhir agar ikon berhenti mulus
      _spin.animateTo(1.0, duration: const Duration(milliseconds: 250)).then((_) {
        if (mounted) _spin.value = 0;
      });
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    _setBusy(true);
    final r = _rangeDates();
    final data = await ApiService.getOperatorOrders(status: _status, query: _search.text, from: r.$1, to: r.$2, page: 1);
    if (!mounted) return;
    setState(() {
      // pembaruan diam-diam yang gagal tidak menghapus data yang sudah tampil
      if (data != null || !silent) _data = data;
      if (data != null) {
        _updatedAt = DateTime.now();
        _page = 1;
        _lastPage = ((data['meta'] as Map?)?['last_page'] as num?)?.toInt() ?? 1;
      }
      _loading = false;
    });
    _setBusy(false);
  }

  /// Tombol refresh: memuat ulang halaman pertama dan memberi tahu hasilnya.
  Future<void> _manualRefresh() async {
    if (_busy) return;
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    await _load(silent: true);
    if (!mounted) return;
    final ok = _updatedAt != null && DateTime.now().difference(_updatedAt!).inSeconds < 5;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(ok ? 'Data transaksi diperbarui' : 'Gagal memuat. Periksa koneksi lalu coba lagi.'),
        backgroundColor: ok ? const Color(0xFF2C3545) : Colors.red,
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _page >= _lastPage) return;
    setState(() => _loadingMore = true);
    final r = _rangeDates();
    final data = await ApiService.getOperatorOrders(status: _status, query: _search.text, from: r.$1, to: r.$2, page: _page + 1);
    if (!mounted) return;
    setState(() {
      _loadingMore = false;
      if (data != null) {
        _page += 1;
        _data = {
          ...data,
          'orders': [...((_data?['orders'] as List?) ?? const []), ...((data['orders'] as List?) ?? const [])],
        };
      }
    });
  }

  /// Aksi kendali mesin (kirim ulang pemanasan, siap diambil, selesai, gagal).
  Future<void> _control(BuildContext sheetCtx, String code, String action, {String? reason}) async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await ApiService.operatorOrderControl(orderCode: code, action: action, reason: reason);
    if (!mounted) return;
    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(res.message), backgroundColor: res.ok ? Colors.green : Colors.red));
    _load(silent: true);
  }

  List<Map<String, dynamic>> get _orders =>
      ((_data?['orders'] as List?) ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Map<String, dynamic> get _summary => _data?['summary'] is Map ? Map<String, dynamic>.from(_data!['summary'] as Map) : <String, dynamic>{};

  // ---------- format ----------
  String _rp(num v) {
    final digits = v.round().abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
      buf.write(digits[i]);
    }
    return 'Rp$buf';
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  DateTime? _time(Map<String, dynamic> o) => DateTime.tryParse((o['paid_at'] ?? o['created_at'] ?? '').toString())?.toLocal();

  String _hm(DateTime? t) => t == null ? '-' : '${_two(t.hour)}:${_two(t.minute)}';

  String _full(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '-';
    return '${_two(t.day)} ${_months[t.month - 1]} ${t.year}, ${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';
  }

  String _dayLabel(DateTime? t) {
    if (t == null) return 'Tanggal tidak diketahui';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(t.year, t.month, t.day);
    final diff = today.difference(d).inDays;
    final base = '${_days[t.weekday % 7]}, ${_two(t.day)} ${_months[t.month - 1]} ${t.year}';
    if (diff == 0) return 'Hari ini • $base';
    if (diff == 1) return 'Kemarin • $base';
    return base;
  }

  _St _style(String status) {
    switch (status) {
      case 'paid':
        return const _St('Dibayar', Color(0xFF047857), Color(0xFFD1FAE5), Icons.verified_outlined);
      case 'processing':
        return const _St('Diproses', Color(0xFF1D4ED8), Color(0xFFDBEAFE), Icons.local_fire_department_outlined);
      case 'completed':
        return const _St('Selesai', Color(0xFF047857), Color(0xFFD1FAE5), Icons.check_circle_outline_rounded);
      case 'pending':
        return const _St('Menunggu Bayar', Color(0xFFC2410C), Color(0xFFFFEDD5), Icons.hourglass_bottom_rounded);
      case 'failed':
        return const _St('Gagal', Color(0xFFB91C1C), Color(0xFFFEE2E2), Icons.error_outline_rounded);
      case 'cancelled':
        return const _St('Dibatalkan', Color(0xFF78350F), Color(0xFFFEF3C7), Icons.block_rounded);
      case 'expired':
        return const _St('Kedaluwarsa', Color(0xFF4B5563), Color(0xFFE5E7EB), Icons.timer_off_outlined);
      default:
        return _St(status.isEmpty ? '-' : status, Colors.black54, const Color(0xFFE5E7EB), Icons.help_outline_rounded);
    }
  }

  _St _payStyle(String status) {
    switch (status.toLowerCase()) {
      case 'paid':
      case 'settlement':
      case 'success':
      case 'capture':
        return const _St('Lunas', Color(0xFF047857), Color(0xFFD1FAE5), Icons.check_circle_rounded);
      case 'pending':
        return const _St('Menunggu', Color(0xFFC2410C), Color(0xFFFFEDD5), Icons.schedule_rounded);
      case 'expired':
      case 'expire':
        return const _St('Kedaluwarsa', Color(0xFF4B5563), Color(0xFFE5E7EB), Icons.timer_off_outlined);
      case 'failed':
      case 'deny':
      case 'cancel':
      case 'cancelled':
        return const _St('Gagal', Color(0xFFB91C1C), Color(0xFFFEE2E2), Icons.cancel_rounded);
      default:
        return _St(status.isEmpty ? '-' : status, Colors.black54, const Color(0xFFE5E7EB), Icons.help_outline_rounded);
    }
  }

  /// Tahap proses mesin untuk pesanan yang sedang berjalan (null bila tidak relevan).
  String? _processLabel(Map<String, dynamic> o) {
    final st = o['status']?.toString() ?? '';
    if (st != 'paid' && st != 'processing') return null;
    final ps = (o['process'] is Map ? (o['process'] as Map)['status'] : null)?.toString();
    if (ps == null) return 'Menunggu mesin';
    switch (ps) {
      case 'queued':
        return 'Antre';
      case 'heating':
        return 'Memanaskan';
      case 'dispensing':
        return 'Mengeluarkan';
      case 'ready_for_pickup':
        return 'Siap diambil';
      default:
        return ps;
    }
  }

  String _items(Map<String, dynamic> o) => ((o['items'] as List?) ?? const [])
      .whereType<Map>()
      .map((i) => '${i['product'] ?? 'Menu'} x${i['quantity'] ?? 1}')
      .join(', ');

  Map<String, dynamic> _customer(Map<String, dynamic> o) => o['customer'] is Map ? Map<String, dynamic>.from(o['customer'] as Map) : <String, dynamic>{};

  void _copy(String text, String what) {
    HapticFeedback.selectionClick();
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what disalin'), duration: const Duration(seconds: 1)));
  }

  // =========================================================================
  // BUILD
  // =========================================================================
  @override
  Widget build(BuildContext context) {
    return OperatorTheme(
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(statusBarColor: AppColors.header, statusBarIconBrightness: Brightness.dark, statusBarBrightness: Brightness.light),
        child: Scaffold(
          backgroundColor: const Color(0xFFF8F9FA),
          body: Column(
            children: [
              _appBar(),
              // garis kemajuan tipis saat data sedang diperbarui
              SizedBox(height: 3, child: _busy ? const LinearProgressIndicator(minHeight: 3, color: OpColors.orange, backgroundColor: Color(0xFFFFE3D3)) : null),
              Expanded(
                child: RefreshIndicator(
                  color: OpColors.orange,
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                    children: [
                      OpReveal(index: 0, child: _header()),
                      const SizedBox(height: 16),
                      OpReveal(index: 1, child: _rangeBar()),
                      const SizedBox(height: 12),
                      OpReveal(index: 1, child: _revenueCard()),
                      const SizedBox(height: 12),
                      OpReveal(index: 2, child: _statRow()),
                      const SizedBox(height: 18),
                      OpReveal(index: 3, child: _searchField()),
                      const SizedBox(height: 12),
                      OpReveal(index: 3, child: _filterBar()),
                      const SizedBox(height: 16),
                      ..._body(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _appBar() {
    return Container(
      color: AppColors.header,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.arrow_back_rounded, color: Colors.black87), onPressed: () => Navigator.maybePop(context)),
              Image.asset('assets/images/logo.jpeg', height: 32, errorBuilder: (c, e, s) => const Icon(Icons.local_fire_department, color: Colors.orange, size: 32)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('HotPay', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                        const SizedBox(width: 4),
                        Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF00C853), shape: BoxShape.circle)),
                      ],
                    ),
                    const Text('TRANSAKSI', style: TextStyle(fontSize: 9, color: Colors.black54, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang',
                onPressed: _busy ? null : _manualRefresh,
                icon: RotationTransition(turns: _spin, child: Icon(Icons.refresh_rounded, color: _busy ? OpColors.orange : const Color(0xFF8D3B00))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final t = _updatedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Pemantauan Transaksi', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C), height: 1.1)),
        const SizedBox(height: 5),
        const Text('Pantau status pembayaran & pesanan pelanggan', style: TextStyle(color: Colors.black54, fontSize: 12.5)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: const Color(0xFFE6F8EE), borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.circle, size: 7, color: Color(0xFF00C853)),
            const SizedBox(width: 6),
            Text(
              t == null ? 'Memuat data...' : 'Diperbarui ${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)} • otomatis tiap 30 detik',
              style: const TextStyle(color: Color(0xFF00834A), fontSize: 10.5, fontWeight: FontWeight.w800),
            ),
          ]),
        ),
      ],
    );
  }

  /// Chip periode: Semua / Hari Ini / 7 Hari / Bulan Ini.
  Widget _rangeBar() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFE9ECFB), borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: _ranges.map((r) {
          final selected = _range == r.$2;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                if (selected) return;
                HapticFeedback.selectionClick();
                setState(() => _range = r.$2);
                _load();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFF1E293B) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(child: Text(r.$1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: selected ? Colors.white : const Color(0xFF475569)))),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _revenueCard() {
    final s = _summary;
    final rangeName = _ranges.firstWhere((r) => r.$2 == _range).$1;
    final label = _status == null ? 'Total Pendapatan • $rangeName' : 'Pendapatan • ${_filters.firstWhere((f) => f.$2 == _status).$1} • $rangeName';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1E293B), Color(0xFF334155)]),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: const Color(0xFF1E293B).withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.payments_outlined, color: Color(0xFFFFB38A), size: 17),
                  const SizedBox(width: 7),
                  Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5, fontWeight: FontWeight.w700))),
                ]),
                const SizedBox(height: 8),
                TweenAnimationBuilder<double>(
                  key: ValueKey(s['total_revenue']),
                  tween: Tween(begin: 0, end: ((s['total_revenue'] as num?) ?? 0).toDouble()),
                  duration: const Duration(milliseconds: 800),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(_rp(v), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, height: 1.05)),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
            child: const Icon(Icons.trending_up_rounded, color: Color(0xFFFF8A3D), size: 28),
          ),
        ],
      ),
    );
  }

  Widget _statRow() {
    final s = _summary;
    return Row(
      children: [
        _statTile('Total', '${s['total_orders'] ?? 0}', Icons.receipt_long_rounded, const Color(0xFF1E293B), const Color(0xFFE3E8FC)),
        const SizedBox(width: 10),
        _statTile('Dibayar', '${s['paid_orders'] ?? 0}', Icons.verified_outlined, const Color(0xFF047857), const Color(0xFFD1FAE5)),
        const SizedBox(width: 10),
        _statTile('Menunggu', '${s['pending_orders'] ?? 0}', Icons.hourglass_bottom_rounded, const Color(0xFFC2410C), const Color(0xFFFFEDD5)),
        const SizedBox(width: 10),
        _statTile('Gagal', '${s['failed_orders'] ?? 0}', Icons.error_outline_rounded, const Color(0xFFB91C1C), const Color(0xFFFEE2E2)),
      ],
    );
  }

  Widget _statTile(String label, String value, IconData icon, Color color, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 11),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.035), blurRadius: 10, offset: const Offset(0, 4))]),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(width: 26, height: 26, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)), child: Icon(icon, size: 14, color: color)),
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: color, height: 1))),
            const SizedBox(height: 3),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.black54, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Widget _searchField() {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.035), blurRadius: 10, offset: const Offset(0, 4))]),
      child: TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        onChanged: (_) {
          setState(() {});
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 450), _load);
        },
        onSubmitted: (_) => _load(),
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: 'Cari kode pesanan, pelanggan, atau menu',
          hintStyle: const TextStyle(fontSize: 12.5, color: Colors.black45, fontWeight: FontWeight.w500),
          prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF8D3B00)),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18, color: Colors.black45),
                  onPressed: () {
                    _search.clear();
                    setState(() {});
                    _load();
                  },
                ),
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: InputBorder.none,
        ),
      ),
    );
  }

  Widget _filterBar() {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (label, value, icon) = _filters[i];
          final selected = _status == value;
          return GestureDetector(
            onTap: () {
              if (selected) return;
              HapticFeedback.selectionClick();
              setState(() => _status = value);
              _load();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: selected ? OpColors.orange : Colors.white,
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: selected ? OpColors.orange : const Color(0xFFE3E7FB)),
                boxShadow: selected ? [BoxShadow(color: OpColors.orange.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))] : null,
              ),
              child: Row(
                children: [
                  Icon(icon, size: 15, color: selected ? Colors.white : const Color(0xFF8D3B00)),
                  const SizedBox(width: 6),
                  Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: selected ? Colors.white : const Color(0xFF1E293B))),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ---------- isi daftar ----------
  List<Widget> _body() {
    if (_loading && _data == null) return List.generate(4, (_) => const _SkeletonCard());
    if (_data == null) {
      return [
        _stateBox(Icons.cloud_off_rounded, 'Transaksi tidak dapat dimuat', 'Periksa koneksi lalu coba lagi.', action: OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: const Text('Coba Lagi'))),
      ];
    }
    final orders = _orders;
    if (orders.isEmpty) {
      return [_stateBox(Icons.receipt_long_outlined, 'Tidak ada transaksi', _search.text.isNotEmpty || _status != null ? 'Tidak ada yang cocok dengan pencarian atau filter ini.' : 'Transaksi akan muncul di sini.')];
    }

    // kelompokkan per tanggal
    final widgets = <Widget>[];
    String? lastDay;
    var n = 0;
    for (final o in orders) {
      final t = _time(o);
      final day = t == null ? '-' : '${t.year}-${t.month}-${t.day}';
      if (day != lastDay) {
        lastDay = day;
        widgets.add(Padding(
          padding: EdgeInsets.only(top: widgets.isEmpty ? 0 : 10, bottom: 10),
          child: Row(children: [
            const Icon(Icons.calendar_today_outlined, size: 13, color: Color(0xFF8D3B00)),
            const SizedBox(width: 7),
            Expanded(child: Text(_dayLabel(t), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF8D3B00)))),
          ]),
        ));
      }
      widgets.add(OpReveal(index: (n++).clamp(0, 5), child: _orderCard(o)));
    }
    final total = ((_data?['meta'] as Map?)?['total'] as num?)?.toInt() ?? orders.length;
    widgets.add(Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        children: [
          Text('${orders.length} dari $total transaksi ditampilkan', style: const TextStyle(fontSize: 11, color: Colors.black45)),
          if (_page < _lastPage) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _loadingMore ? null : _loadMore,
              icon: _loadingMore
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: OpColors.orange))
                  : const Icon(Icons.expand_more_rounded, size: 20),
              label: Text(_loadingMore ? 'Memuat...' : 'Muat Lebih Banyak', style: const TextStyle(fontWeight: FontWeight.w800)),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF1E293B),
                side: const BorderSide(color: Color(0xFFD5DBF4)),
                backgroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ],
      ),
    ));
    return widgets;
  }

  Widget _stateBox(IconData icon, String title, String sub, {Widget? action}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        children: [
          Container(padding: const EdgeInsets.all(18), decoration: const BoxDecoration(color: Color(0xFFFFF0E3), shape: BoxShape.circle), child: Icon(icon, size: 30, color: const Color(0xFFD84315))),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
          const SizedBox(height: 4),
          Text(sub, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          if (action != null) ...[const SizedBox(height: 14), action],
        ],
      ),
    );
  }

  // ---------- kartu transaksi ----------
  Widget _orderCard(Map<String, dynamic> o) {
    final st = _style(o['status']?.toString() ?? '');
    final pay = _payStyle(o['payment_status']?.toString() ?? 'pending');
    final cust = _customer(o);
    final name = (cust['name']?.toString().trim().isNotEmpty ?? false) ? cust['name'].toString().trim() : 'Tamu';
    final phone = (cust['phone'] ?? '').toString();
    final items = _items(o);
    final code = o['order_code']?.toString() ?? '-';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 14, offset: const Offset(0, 5))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showDetail(o),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // garis status di kiri
                Container(width: 5, color: st.fg),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(code, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF475569), letterSpacing: 0.2))),
                            const SizedBox(width: 8),
                            _pill(st),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(color: const Color(0xFFFFF0E3), borderRadius: BorderRadius.circular(11)),
                              child: const Icon(Icons.restaurant_rounded, size: 18, color: Color(0xFFD84315)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(items.isEmpty ? '-' : items, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF1E1E2C), height: 1.2))),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Icon(Icons.person_outline_rounded, size: 14, color: Colors.black45),
                            const SizedBox(width: 5),
                            Expanded(child: Text('$name${phone.isEmpty ? '' : ' • $phone'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Colors.black54, fontWeight: FontWeight.w500))),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Divider(height: 1, color: Color(0xFFEEF0FA)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _miniChip(Icons.qr_code_2_rounded, (o['payment_method'] ?? 'QRIS').toString(), const Color(0xFFE3E8FC), const Color(0xFF1E293B)),
                                  _miniChip(pay.icon, pay.label, pay.bg, pay.fg),
                                  _miniChip(Icons.schedule_rounded, _hm(_time(o)), const Color(0xFFF1F5F9), const Color(0xFF475569)),
                                  if (_processLabel(o) != null) _miniChip(Icons.precision_manufacturing_outlined, _processLabel(o)!, const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(_rp((o['total_amount'] as num?) ?? 0), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFFD84315))),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(_St s) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: s.bg, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(s.icon, size: 12, color: s.fg),
          const SizedBox(width: 4),
          Text(s.label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: s.fg)),
        ]),
      );

  Widget _miniChip(IconData icon, String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: fg)),
        ]),
      );

  // ---------- detail transaksi ----------
  void _showDetail(Map<String, dynamic> o) {
    final st = _style(o['status']?.toString() ?? '');
    final pay = _payStyle(o['payment_status']?.toString() ?? 'pending');
    final cust = _customer(o);
    final code = o['order_code']?.toString() ?? '-';
    final ref = (o['payment_reference'] ?? '').toString();
    final items = ((o['items'] as List?) ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => OperatorTheme(
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.86),
          decoration: const BoxDecoration(color: Color(0xFFF8F9FA), borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: Text('Detail Transaksi', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C)))),
                      _pill(st),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF1E293B), Color(0xFF334155)]), borderRadius: BorderRadius.circular(18)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Total Pembayaran', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(_rp((o['total_amount'] as num?) ?? 0), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                          ]),
                        ),
                        _pill(pay),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _detailSection('Pesanan', [
                    if (items.isEmpty) const Text('-')
                    else
                      ...items.map((i) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: const Color(0xFFFFE3D3), borderRadius: BorderRadius.circular(8)),
                                child: Text('${i['quantity'] ?? 1}x', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFFC2410C))),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Text('${i['product'] ?? 'Menu'}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
                              if (i['slot'] != null) Text('SLOT ${i['slot']}', style: const TextStyle(fontSize: 10.5, color: Colors.black45, fontWeight: FontWeight.w700)),
                            ]),
                          )),
                  ]),
                  const SizedBox(height: 12),
                  _detailSection('Pelanggan', [
                    _kv('Nama', (cust['name'] ?? 'Tamu').toString()),
                    if ((cust['phone'] ?? '').toString().isNotEmpty) _kv('Telepon', cust['phone'].toString(), onCopy: () => _copy(cust['phone'].toString(), 'Nomor telepon')),
                  ]),
                  const SizedBox(height: 12),
                  _detailSection('Pembayaran', [
                    _kv('Kode Pesanan', code, onCopy: () => _copy(code, 'Kode pesanan')),
                    _kv('Metode', (o['payment_method'] ?? 'QRIS').toString()),
                    _kv('Status', pay.label),
                    if (ref.isNotEmpty) _kv('Referensi', ref, onCopy: () => _copy(ref, 'Referensi')),
                  ]),
                  if (o['process'] is Map) ...[
                    const SizedBox(height: 12),
                    _detailSection('Proses Mesin', [
                      _kv('Tahap', _processLabel(o) ?? ((o['process'] as Map)['status']?.toString() ?? '-')),
                      if ((o['process'] as Map)['heating_started_at'] != null) _kv('Mulai panas', _full((o['process'] as Map)['heating_started_at'].toString())),
                      if ((o['process'] as Map)['completed_at'] != null) _kv('Selesai', _full((o['process'] as Map)['completed_at'].toString())),
                      if (((o['process'] as Map)['error_message'] ?? '').toString().isNotEmpty) _kv('Catatan', (o['process'] as Map)['error_message'].toString()),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  _detailSection('Waktu', [
                    _kv('Dipesan', _full(o['created_at']?.toString())),
                    _kv('Dibayar', o['paid_at'] == null ? 'Belum dibayar' : _full(o['paid_at'].toString())),
                  ]),
                  ..._actionButtons(ctx, o),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: TextButton.styleFrom(backgroundColor: const Color(0xFFE9ECFF), padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      child: const Text('Tutup', style: TextStyle(color: Color(0xFF1E293B), fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Tombol aksi operator, hanya yang relevan dengan status pesanan.
  List<Widget> _actionButtons(BuildContext ctx, Map<String, dynamic> o) {
    final code = o['order_code']?.toString() ?? '';
    final st = o['status']?.toString() ?? '';
    final paidAt = o['paid_at'];
    final proc = o['process'] is Map ? Map<String, dynamic>.from(o['process'] as Map) : null;
    final procEnded = proc != null && (proc['status'] == 'completed' || proc['status'] == 'failed');
    final canRetry = paidAt != null && (st == 'paid' || st == 'processing' || st == 'failed');
    final canManage = proc != null && !procEnded;
    if (!canRetry && !canManage) return const [];

    Widget btn(String label, IconData icon, Color bg, Color fg, VoidCallback onTap) => Expanded(
          child: TextButton.icon(
            onPressed: onTap,
            icon: Icon(icon, size: 16, color: fg),
            label: Text(label, textAlign: TextAlign.center, style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w800)),
            style: TextButton.styleFrom(backgroundColor: bg, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          ),
        );

    return [
      const SizedBox(height: 14),
      _detailSection('Aksi Operator', [
        const Text('Gunakan bila proses mesin macet atau perlu ditandai manual.', style: TextStyle(fontSize: 11, color: Colors.black54)),
        const SizedBox(height: 10),
        if (canRetry)
          Row(children: [
            btn('Kirim Ulang Pemanasan', Icons.replay_rounded, const Color(0xFFFF6A13), Colors.white, () async {
              if (await _confirm(ctx, 'Kirim ulang pemanasan?', 'Perintah pemanasan untuk $code akan dikirim ke mesin lagi.')) {
                if (ctx.mounted) _control(ctx, code, 'retry');
              }
            }),
          ]),
        if (canManage) ...[
          if (canRetry) const SizedBox(height: 8),
          Row(children: [
            btn('Siap Diambil', Icons.takeout_dining_outlined, const Color(0xFFDBEAFE), const Color(0xFF1D4ED8), () async {
              if (await _confirm(ctx, 'Tandai siap diambil?', 'Pelanggan akan melihat pesanan $code siap diambil.')) {
                if (ctx.mounted) _control(ctx, code, 'ready');
              }
            }),
            const SizedBox(width: 8),
            btn('Selesaikan', Icons.check_circle_outline_rounded, const Color(0xFFD1FAE5), const Color(0xFF047857), () async {
              if (await _confirm(ctx, 'Selesaikan pesanan?', 'Pesanan $code akan ditandai selesai.')) {
                if (ctx.mounted) _control(ctx, code, 'complete');
              }
            }),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            btn('Tandai Gagal', Icons.report_gmailerrorred_rounded, const Color(0xFFFEE2E2), const Color(0xFFB91C1C), () async {
              final reason = await _askReason(ctx);
              if (reason != null && ctx.mounted) _control(ctx, code, 'fail', reason: reason);
            }),
          ]),
        ],
      ]),
    ];
  }

  Future<bool> _confirm(BuildContext ctx, String title, String message) async {
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
        content: Text(message, style: const TextStyle(fontSize: 13, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6A13), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: const Text('Ya, Lanjutkan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<String?> _askReason(BuildContext ctx) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: ctx,
      builder: (d) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Tandai proses gagal', style: TextStyle(fontWeight: FontWeight.w900)),
        content: TextField(controller: c, maxLength: 200, autofocus: true, decoration: const InputDecoration(hintText: 'Alasan (wajib), mis. pemanas tidak menyala')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          TextButton(
            onPressed: () {
              final t = c.text.trim();
              if (t.isNotEmpty) Navigator.pop(d, t);
            },
            child: const Text('Tandai Gagal', style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    c.dispose();
    return r;
  }

  Widget _detailSection(String title, List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF8D3B00), letterSpacing: 0.6)),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      );

  Widget _kv(String k, String v, {VoidCallback? onCopy}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 92, child: Text(k, style: const TextStyle(fontSize: 12, color: Colors.black54))),
            Expanded(child: Text(v, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E1E2C)))),
            if (onCopy != null)
              InkWell(onTap: onCopy, borderRadius: BorderRadius.circular(8), child: const Padding(padding: EdgeInsets.all(3), child: Icon(Icons.copy_rounded, size: 15, color: Color(0xFF8D3B00)))),
          ],
        ),
      );
}

/// Kerangka pemuatan (skeleton) yang berdenyut halus.
class _SkeletonCard extends StatefulWidget {
  const _SkeletonCard();

  @override
  State<_SkeletonCard> createState() => _SkeletonCardState();
}

class _SkeletonCardState extends State<_SkeletonCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(width: w, height: h, decoration: BoxDecoration(color: const Color(0xFFE9EBF5), borderRadius: BorderRadius.circular(6)));
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Opacity(
        opacity: 0.45 + 0.55 * _c.value,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [bar(130, 12), bar(70, 18)]),
              const SizedBox(height: 14),
              bar(190, 16),
              const SizedBox(height: 10),
              bar(150, 11),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [bar(120, 18), bar(80, 18)]),
            ],
          ),
        ),
      ),
    );
  }
}
