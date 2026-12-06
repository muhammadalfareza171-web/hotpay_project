import 'package:flutter/material.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/operator_theme.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/alert_snooze.dart';
import '../../core/utils/food_images.dart';
import '../../widgets/app_image.dart';
import 'inventory_screen.dart';
import 'operator_orders_screen.dart';
import 'revenue_screen.dart';
import 'widgets/critical_stock_sheet.dart';
import 'widgets/quick_restock_sheet.dart';
import 'widgets/sales_bar_chart.dart';
import 'widgets/operator_chrome.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with SingleTickerProviderStateMixin {
  int _selectedTrend = 0; // 0 = Hari, 1 = Minggu, 2 = Bulan (default: Hari, sesuai desain)

  Map<String, dynamic>? _dashData;
  Map<String, dynamic>? _operator;
  List<Map<String, dynamic>> _alerts = [];
  bool _loading = true;
  bool _loadFailed = false;

  // Tombol "perbarui status mesin" di kartu kios
  late final AnimationController _syncCtrl;
  bool _refreshingMachine = false;

  @override
  void initState() {
    super.initState();
    _syncCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _load();
  }

  @override
  void dispose() {
    _syncCtrl.dispose();
    super.dispose();
  }

  /// Muat ulang status mesin asli dari server (online/offline, suhu, ping, terakhir terhubung).
  /// Tidak memalsukan heartbeat: hasilnya persis apa yang terakhir dilaporkan mesin.
  Future<void> _refreshMachine() async {
    if (_refreshingMachine) return;
    setState(() => _refreshingMachine = true);
    _syncCtrl.repeat();
    final started = DateTime.now();

    final dash = await ApiService.getOperatorDashboard();

    // beri waktu putar minimal supaya terasa ada proses
    final elapsed = DateTime.now().difference(started);
    if (elapsed < const Duration(milliseconds: 800)) {
      await Future.delayed(const Duration(milliseconds: 800) - elapsed);
    }
    if (!mounted) return;

    _syncCtrl
      ..stop()
      ..reset();
    setState(() {
      _refreshingMachine = false;
      if (dash != null) {
        _dashData = dash;
        _loadFailed = false;
      }
    });

    if (dash == null) {
      _showMachineSnack('Gagal memperbarui. Periksa koneksi internet Anda.', Icons.wifi_off_rounded, const Color(0xFFB91C1C));
    } else if (_simulatedIdle) {
      _showMachineSnack('Mode simulasi • mesin belum mengirim sinyal', Icons.science_outlined, const Color(0xFFB45309));
    } else if (_online) {
      final ms = _latency;
      _showMachineSnack(ms == null ? 'Mesin online. Status diperbarui.' : 'Mesin online • jaringan ${ms.round()}ms', Icons.check_circle_rounded, const Color(0xFF047857));
    } else {
      _showMachineSnack('Mesin offline • terakhir terhubung ${_lastSeenText()}', Icons.error_outline_rounded, const Color(0xFFB45309));
    }
  }

  void _showMachineSnack(String message, IconData icon, Color color) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: color,
          duration: const Duration(seconds: 3),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          content: Row(
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(message, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13))),
            ],
          ),
        ),
      );
  }

  /// Semua data dashboard berasal dari server (database), tidak ada angka tetap.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    final results = await Future.wait([
      ApiService.getOperatorDashboard(),
      ApiService.getOperatorAlerts(),
      ApiService.getOperatorProfile(),
    ]);
    if (!mounted) return;
    final dash = results[0] as Map<String, dynamic>?;
    setState(() {
      _dashData = dash;
      _alerts = (results[1] as List<Map<String, dynamic>>?) ?? [];
      final prof = results[2] as Map<String, dynamic>;
      _operator = prof.isEmpty ? null : prof;
      _loadFailed = dash == null;
      _loading = false;
    });
    if (dash != null) _maybeAutoShowCritical();
  }

  int get _unreadNotifications {
    final v = _dashData?['unread_notifications_count'];
    return v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;
  }

  // ---------- format ----------
  String _rp(num v) {
    final n = v.round();
    final digits = n.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
      buf.write(digits[i]);
    }
    return 'Rp${n < 0 ? '-' : ''}$buf';
  }

  /// 2400000 -> "2.4jt", 3150000 -> "3.15jt", 85000 -> "85k".
  String _short(num v) {
    if (v >= 1000000) {
      var s = (v / 1000000).toStringAsFixed(2);
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
      return '${s}jt';
    }
    if (v >= 1000) return '${(v / 1000).round()}k';
    return '${v.round()}';
  }

  /// Bentuk data grafik dari /dashboard/operator -> trends (0 harian, 1 mingguan, 2 bulanan).
  Map<int, Map<String, dynamic>> get _trendData {
    final raw = _dashData?['trends'];
    Map<String, dynamic>? pick(int i) {
      if (raw is List && raw.length > i && raw[i] is Map) return Map<String, dynamic>.from(raw[i] as Map);
      if (raw is Map && raw['$i'] is Map) return Map<String, dynamic>.from(raw['$i'] as Map);
      return null;
    }

    Map<String, dynamic> build(int i) {
      final t = pick(i);
      if (t == null) {
        return {
          'title': _loading ? 'Memuat...' : 'Data belum tersedia',
          'avg': '-',
          'target': null,
          'labels': <String>['-'],
          'values': <double>[0.0],
          'texts': <String>[''],
          'raw': <double>[0.0],
          'full': <String>['Rp0'],
          'avgNum': null,
          'targetNum': null,
          'peak': '-',
          'peakIndex': -1,
          'currentIndex': 0,
          'current': 'Rp0',
        };
      }
      final labels = List<String>.from((t['labels'] as List).map((e) => e.toString()));
      final vals = (t['values'] as List).map((e) => (e as num).toDouble()).toList();
      final maxV = vals.isEmpty ? 0.0 : vals.reduce((a, b) => a > b ? a : b);
      final norm = vals.map((v) => maxV <= 0 ? 0.03 : (v / maxV).clamp(0.03, 1.0).toDouble()).toList();
      final peak = t['peak'];
      final target = t['target'];
      const months = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
      return {
        'title': i == 0 ? 'Harian (Bulan ${months[DateTime.now().month - 1]})' : (t['title']?.toString() ?? ''),
        'avg': '${_rp((t['average'] as num?) ?? 0)}${t['unit'] ?? ''}',
        'target': (target is num && target > 0) ? _rp(target) : null,
        'labels': labels,
        'values': norm,
        'texts': vals.map((v) => _short(v)).toList(),
        'raw': vals,
        'full': vals.map((v) => _rp(v)).toList(),
        'avgNum': (t['average'] as num?)?.toDouble(),
        'targetNum': (target is num && target > 0) ? target.toDouble() : null,
        'peak': peak is Map ? '${peak['label']} (Rp${_short((peak['value'] as num?) ?? 0)})' : '-',
        'peakIndex': (maxV > 0) ? vals.indexOf(maxV) : -1,
        'currentIndex': (t['current_index'] is num) ? (t['current_index'] as num).toInt().clamp(0, labels.length - 1) : labels.length - 1,
        'current': 'Rp${_short((t['current'] as num?) ?? 0)}',
      };
    }

    return {0: build(0), 1: build(1), 2: build(2)};
  }

  Map<String, dynamic> get _summary =>
      _dashData?['summary'] is Map ? Map<String, dynamic>.from(_dashData!['summary'] as Map) : <String, dynamic>{};
  Map<String, dynamic> get _machine =>
      _dashData?['machine'] is Map ? Map<String, dynamic>.from(_dashData!['machine'] as Map) : <String, dynamic>{};
  List<Map<String, dynamic>> get _soldToday => (_dashData?['sold_today'] is List)
      ? (_dashData!['sold_today'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  bool get _online => _machine['status']?.toString().toUpperCase() == 'ONLINE';

  /// Online hanya karena mode simulasi server (mesin belum mengirim sinyal sama sekali).
  bool get _simulatedIdle => _machine['is_simulated'] == true;

  /// "#VM001" (menambahkan # bila server mengirim "VM001").
  String get _kioskId {
    final id = _machine['id']?.toString() ?? '';
    if (id.isEmpty) return '';
    return id.startsWith('#') ? id : '#$id';
  }

  String get _location => _machine['location']?.toString() ?? '';

  num? _num(dynamic v) => v is num ? v : num.tryParse(v?.toString() ?? '');

  /// Suhu asli mesin bila dikirim server, kalau tidak pakai suhu target.
  /// Backend mengirim `temperature_c` (suhu nyata dari mesin) dan `target_temperature` (rata-rata target slot).
  num? get _temperature => _num(_machine['temperature_c'] ?? _machine['temperature'] ?? _machine['current_temperature'] ?? _machine['target_temperature']);
  bool get _temperatureIsLive => _num(_machine['temperature_c'] ?? _machine['temperature'] ?? _machine['current_temperature']) != null;

  /// Latensi jaringan nyata dari mesin (`network_ms`).
  num? get _latency => _num(_machine['network_ms'] ?? _machine['latency_ms'] ?? _machine['ping_ms']);

  String? _serverLabel(String key) {
    final v = _machine[key]?.toString();
    return (v == null || v.isEmpty || v == '-') ? null : v;
  }

  String _lastSeenText() {
    final raw = _machine['last_seen_at']?.toString();
    if (raw == null || raw.isEmpty) return 'Belum pernah terhubung';
    final t = DateTime.tryParse(raw);
    if (t == null) return '-';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Baru saja';
    if (d.inMinutes < 60) return '${d.inMinutes} menit lalu';
    if (d.inHours < 24) return '${d.inHours} jam lalu';
    return '${d.inDays} hari lalu';
  }

  /// Pop-up "Stok Kritis!" (sesuai desain Figma). Lonceng & tombol "Lihat Stok" membukanya;
  /// dashboard dimuat ulang setelah restok / tunda agar banner & badge ikut diperbarui.
  void _openNotifications() => CriticalStockSheet.show(context, onChanged: _load);

  /// Pop-up otomatis tampil sekali per sesi aplikasi bila ada stok kritis (seperti di Figma).
  static bool _criticalAutoShown = false;

  Future<void> _maybeAutoShowCritical() async {
    if (_criticalAutoShown || AlertSnooze.isActive) return;
    _criticalAutoShown = true;
    final d = await ApiService.getOperatorCritical();
    if (!mounted) return;
    if (d?['is_snoozed'] == true) return; // sedang ditunda di server
    final slots = d?['slots'];
    if (slots is List && slots.isNotEmpty) _openNotifications();
  }

  /// Ketuk kartu makanan -> sheet "Aksi Cepat Slot & Restok Makanan" untuk slot itu (data dari database).
  void _openRestockFor(Map<String, dynamic> f) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OperatorTheme(
        child: QuickRestockSheet(slots: [f], kioskId: _kioskId, temperature: _temperature, onRestocked: _load),
      ),
    );
  }

  void _goTo(Widget page) {
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(pageBuilder: (context, animation, secondaryAnimation) => page, transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero),
    );
  }

  BoxDecoration get _cardDeco => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 4))],
      );

  @override
  Widget build(BuildContext context) {
    return OperatorTheme(
      child: Scaffold(
      backgroundColor: AppColors.background,
      appBar: OperatorAppBar(hasUnread: _unreadNotifications > 0, onBell: _openNotifications),
      body: RefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildGreeting(),
              const SizedBox(height: 16),
              _buildMachineStatusCard(),
              const SizedBox(height: 14),
              _buildStatGrid(),
              const SizedBox(height: 14),
              if (_alerts.isNotEmpty && !AlertSnooze.isActive) ...[
                _buildAlertBanner(),
                const SizedBox(height: 14),
              ],
              _buildSalesChartSection(),
              const SizedBox(height: 22),
              _buildSoldTodaySection(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: OperatorBottomNav(
        currentIndex: 0,
        onTap: (index) {
          if (index == 1) _goTo(const InventoryScreen());
          if (index == 2) _goTo(const RevenueScreen());
        },
      ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Sapaan + status online
  // ---------------------------------------------------------------------------
  Widget _buildGreeting() {
    final name = (_operator?['name']?.toString() ?? 'Operator').split(' ').first;
    final partner = (_operator?['partner_name'] ?? _operator?['business_name'] ?? _operator?['mitra_name'])?.toString();
    final parts = _location.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final city = parts.length >= 2 ? parts[1] : (parts.isEmpty ? '' : parts.first); // "PT. Jaya Abadi, Mukakuning, Batam" -> Mukakuning
    final sub = [if (partner != null && partner.isNotEmpty) partner, if (city.isNotEmpty) city].join(' • ');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Halo $name! 👋', style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: AppColors.textPrimary, height: 1.15)),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.storefront_outlined, size: 15, color: Color(0xFFC2410C)),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(sub.isEmpty ? 'HotPay' : sub,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: OpColors.brownText)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: _online ? const Color(0xFF059669) : Colors.red, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(_online ? 'Online' : 'Offline', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Kartu kios: status, suhu, jaringan
  // ---------------------------------------------------------------------------
  Widget _buildMachineStatusCard() {
    final temp = _temperature;
    final latency = _latency;
    final netValue = latency != null ? '${latency.round()}ms' : (_online ? 'Online' : 'Offline');
    final netSub = _serverLabel('network_status') ?? (!_online ? 'Terputus' : (latency == null ? 'Mesin' : (latency < 300 ? 'Stabil' : 'Lambat')));
    final tempSub = temp == null ? '' : (_temperatureIsLive ? (_serverLabel('temperature_status') ?? (temp >= 60 ? 'Panas' : 'Hangat')) : 'Target');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Kios $_kioskId', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: _online ? OpColors.mint : const Color(0xFFFECACA), borderRadius: BorderRadius.circular(8)),
                child: Text(_online ? 'AKTIF' : 'NONAKTIF',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _online ? OpColors.mintText : const Color(0xFF991B1B))),
              ),
              const Spacer(),
              Tooltip(
                message: 'Perbarui status mesin',
                child: InkWell(
                  onTap: _refreshingMachine ? null : _refreshMachine,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _refreshingMachine ? const Color(0xFFFFE3D6) : OpColors.lavender,
                      shape: BoxShape.circle,
                    ),
                    child: RotationTransition(
                      turns: _syncCtrl,
                      child: Icon(Icons.sync_rounded, size: 18, color: _refreshingMachine ? const Color(0xFFEA580C) : OpColors.brownText),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 14, color: OpColors.brownText),
              const SizedBox(width: 4),
              Flexible(child: Text(_location.isEmpty ? '-' : _location, style: const TextStyle(color: OpColors.brownText, fontSize: 12))),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _miniStatus(
                  icon: Icons.thermostat_rounded,
                  iconBg: const Color(0xFFFFDCCB),
                  iconColor: const Color(0xFFC2410C),
                  title: _temperatureIsLive || temp == null ? 'SUHU RUANG' : 'SUHU TARGET',
                  value: temp == null ? '-' : '${temp.round()}°C',
                  sub: tempSub,
                  subColor: const Color(0xFFC2410C),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _miniStatus(
                  icon: Icons.wifi_rounded,
                  iconBg: const Color(0xFFDCE4FF),
                  iconColor: OpColors.navy,
                  title: 'JARINGAN',
                  value: netValue,
                  sub: netSub,
                  subColor: _online ? const Color(0xFF059669) : Colors.red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(_simulatedIdle ? Icons.science_outlined : Icons.schedule_rounded,
                  size: 14, color: _simulatedIdle ? const Color(0xFFEA580C) : OpColors.brownText),
              const SizedBox(width: 5),
              Text(_simulatedIdle ? 'Mode simulasi • tanpa mesin fisik' : 'Terakhir diperbarui: ${_lastSeenText()}',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _simulatedIdle ? const Color(0xFFEA580C) : OpColors.brownText)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStatus({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String value,
    required String sub,
    required Color subColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: OpColors.lavender, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: OpColors.brownText, letterSpacing: 0.3)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                      const SizedBox(width: 4),
                      Text(sub, style: TextStyle(fontSize: 10, color: subColor, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4 kartu ringkasan
  // ---------------------------------------------------------------------------
  Widget _buildStatGrid() {
    final top = _summary['top_seller']?.toString();
    num? topSold = _num(_summary['top_seller_sold']);
    if (topSold == null && top != null) {
      for (final f in _soldToday) {
        if (f['product_name']?.toString() == top) topSold = _num(f['sold']);
      }
    }
    const big = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textPrimary);
    const unit = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: OpColors.brownText);

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.75,
      children: [
        _statCard('Pendapatan Hari Ini', Icons.payments_outlined, const Color(0xFFFFE0D0), const Color(0xFFC2410C),
            [TextSpan(text: _rp((_summary['revenue_today'] as num?) ?? 0), style: big)],
            onTap: () => _goTo(const RevenueScreen())),
        _statCard('Total Transaksi', Icons.receipt_long_outlined, const Color(0xFFDCE4FF), OpColors.navy,
            [TextSpan(text: '${_summary['total_transactions'] ?? 0}', style: big), const TextSpan(text: ' Trx', style: unit)],
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OperatorOrdersScreen())).then((_) => _load())),
        _statCard('Stok Tersisa', Icons.archive_outlined, const Color(0xFFDCE4FF), OpColors.navy, [
          TextSpan(text: '${_summary['stock_remaining'] ?? 0}', style: big),
          TextSpan(text: '/${_summary['stock_total'] ?? 0}', style: big.copyWith(fontWeight: FontWeight.w500, color: OpColors.brownText)),
          const TextSpan(text: ' Porsi', style: unit),
        ], onTap: () => _goTo(const InventoryScreen())),
        _statCard('Terlaris Hari ini', Icons.lunch_dining_outlined, const Color(0xFFB8F5DC), OpColors.mintText, [
          TextSpan(text: (top == null || top.isEmpty) ? '-' : top, style: big.copyWith(fontSize: 19)),
          if (topSold != null) TextSpan(text: ' /${topSold.round()} Porsi', style: unit.copyWith(fontSize: 10.5)),
        ], onTap: () => _goTo(const RevenueScreen())),
      ],
    );
  }

  Widget _statCard(String title, IconData icon, Color bg, Color fg, List<InlineSpan> value, {VoidCallback? onTap}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: _cardDeco,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: OpColors.brownText))),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Icon(icon, size: 15, color: fg),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(TextSpan(children: value)),
          ),
        ],
      ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Banner stok menipis
  // ---------------------------------------------------------------------------
  Widget _buildAlertBanner() {
    final a = _alerts.first;
    final habis = a['is_out_of_stock'] == true;
    final more = _alerts.length > 1 ? '  (+${_alerts.length - 1} lainnya)' : '';
    final qty = a['stock_qty'];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: OpColors.peach, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: OpColors.orange, borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.warning_rounded, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFFFCDB6), borderRadius: BorderRadius.circular(5)),
                      child: Text(habis ? 'STOK HABIS' : 'STOK MENIPIS',
                          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: OpColors.brown, letterSpacing: 0.3)),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text('Slot ${a['slot_code']}$more',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: OpColors.brown, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(habis ? '${a['product_name']} habis' : '${a['product_name']} tersisa $qty porsi',
                    maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.textPrimary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () => _goTo(const InventoryScreen()), // redirect ke tab Stok (tengah)
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E1708),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            ),
            child: const Text('Lihat Stok', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tren penjualan
  // ---------------------------------------------------------------------------
  Widget _buildSalesChartSection() {
    final d = _trendData[_selectedTrend]!;
    final labels = d['labels'] as List<String>;
    final texts = d['texts'] as List<String>;
    final peakIndex = d['peakIndex'] as int;
    final currentIndex = d['currentIndex'] as int;
    final target = d['target'] as String?;
    final unitName = ['Hari', 'Mgg', 'Bln'][_selectedTrend];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Tren Penjualan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                    Text(d['title'] as String, style: const TextStyle(fontSize: 11, color: OpColors.brownText)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: OpColors.lavenderDeep, borderRadius: BorderRadius.circular(20)),
                child: Row(children: [_trendTab('Hari', 0), _trendTab('Minggu', 1), _trendTab('Bulan', 2)]),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: OpColors.lavender, borderRadius: BorderRadius.circular(12)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text.rich(TextSpan(style: const TextStyle(fontSize: 10, color: OpColors.brownText), children: [
                  const TextSpan(text: 'Rata-rata: '),
                  TextSpan(text: (d['avg'] as String), style: const TextStyle(fontWeight: FontWeight.w800, color: OpColors.navy)),
                ])),
                if (target != null)
                  Text.rich(TextSpan(style: const TextStyle(fontSize: 10, color: OpColors.brownText), children: [
                    const TextSpan(text: 'Target: '),
                    TextSpan(text: target, style: const TextStyle(fontWeight: FontWeight.w800, color: OpColors.navy)),
                  ])),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SalesBarChart(
            key: ValueKey('trend-$_selectedTrend-${labels.length}-${(d['raw'] as List<double>).fold<double>(0, (a, b) => a + b)}'),
            labels: labels,
            values: d['raw'] as List<double>,
            shortTexts: texts,
            fullTexts: d['full'] as List<String>,
            peakIndex: peakIndex,
            currentIndex: currentIndex,
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: OpColors.lavender, borderRadius: BorderRadius.circular(12)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.circle, size: 9, color: Color(0xFF131B2E)),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text('Puncak: ${d['peak']}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: OpColors.navy)),
                    ),
                  ]),
                ),
                const SizedBox(width: 8),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.circle, size: 9, color: Color(0xFFFF6A13)),
                  const SizedBox(width: 5),
                  Text.rich(TextSpan(style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: OpColors.navy), children: [
                    TextSpan(text: '$unitName ini: '),
                    TextSpan(text: d['current'] as String, style: const TextStyle(color: Color(0xFFC2410C), fontWeight: FontWeight.w800)),
                  ])),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _trendTab(String title, int index) {
    final selected = _selectedTrend == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedTrend = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(color: selected ? OpColors.navy : Colors.transparent, borderRadius: BorderRadius.circular(20)),
        child: Text(title, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: selected ? Colors.white : OpColors.brownText)),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Makanan terjual hari ini
  // ---------------------------------------------------------------------------
  Widget _buildSoldTodaySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text('Makanan Terjual Hari Ini', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFFDCE3FA), borderRadius: BorderRadius.circular(12)),
              child: Text('${_soldToday.length} Menu Aktif', style: const TextStyle(fontSize: 10, color: Color(0xFF475069), fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_loading)
          const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
        else if (_loadFailed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Column(children: [
                const Text('Data dashboard tidak dapat dimuat.', style: TextStyle(color: Colors.black54)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _load, child: const Text('Coba Lagi')),
              ]),
            ),
          )
        else if (_soldToday.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('Belum ada menu terpasang di mesin.', style: TextStyle(color: Colors.black54))),
          )
        else
          ..._soldToday.map(_buildFoodItem),
      ],
    );
  }

  Widget _buildFoodItem(Map<String, dynamic> f) {
    final name = f['product_name']?.toString() ?? '-';
    final qty = _num(f['stock_qty'])?.toInt() ?? 0;
    final isLow = f['is_low'] == true || qty == 0;
    final habis = qty == 0;
    final photo = FoodImages.resolve(name, f['image_url']?.toString() ?? '');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openRestockFor(f),
      child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AppImage(assetPath: photo, width: 60, height: 60, fit: BoxFit.cover, placeholderLabel: name),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.textPrimary))),
                    const SizedBox(width: 6),
                    Text(_rp((f['revenue'] as num?) ?? 0), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.textPrimary)),
                  ],
                ),
                const SizedBox(height: 1),
                Row(
                  children: [
                    Text('${f['sold'] ?? 0} porsi terjual', style: const TextStyle(color: OpColors.brownText, fontSize: 11.5)),
                    const SizedBox(width: 6),
                    const Icon(Icons.circle, size: 4, color: Color(0xFFF1B7A0)),
                    const SizedBox(width: 6),
                    Text('Slot ${f['slot_code'] ?? '-'}', style: const TextStyle(color: OpColors.brownText, fontSize: 10.5, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: isLow ? const Color(0xFFFFD9CC) : OpColors.mint, borderRadius: BorderRadius.circular(7)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isLow)
                            const Text('! ', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFFC2410C)))
                          else
                            const Icon(Icons.circle, size: 7, color: OpColors.mintText),
                          if (!isLow) const SizedBox(width: 4),
                          Text(habis ? 'Habis' : (isLow ? 'Sisa $qty Porsi' : 'Siap Saji'),
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: isLow ? const Color(0xFFC2410C) : OpColors.mintText)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(isLow ? 'Perlu Restok' : 'Sisa $qty porsi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: isLow ? const Color(0xFF9A3412) : OpColors.brownText)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}
