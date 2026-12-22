import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/receipt/file_exporter.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/operator_theme.dart';
import '../../core/utils/food_images.dart';
import '../../widgets/app_image.dart';
import '../../widgets/press_bounce.dart';
import 'dashboard_screen.dart';
import 'inventory_screen.dart';
import 'operator_orders_screen.dart';
import 'profile_operator_screen.dart';
import 'widgets/critical_stock_sheet.dart';
import 'widgets/op_reveal.dart';
import 'widgets/operator_chrome.dart';
import 'widgets/sales_trend_card.dart';

class RevenueScreen extends StatefulWidget {
  const RevenueScreen({super.key});

  @override
  State<RevenueScreen> createState() => _RevenueScreenState();
}

class _RevenueScreenState extends State<RevenueScreen> {
  String _selectedExportPeriod = 'Hari Ini';
  String _exportFormat = 'xlsx'; // xlsx | csv
  bool _exporting = false;

  Map<String, dynamic>? _rev;
  bool _loading = true;
  bool _loadFailed = false;
  DateTime? _updatedAt;

  static const _months = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  static const _periodKeys = {
    'Hari Ini': 'today',
    'Minggu Ini': 'week',
    'Bulan Ini': 'month',
    'Tahun Ini': 'year',
  };

  static const _periodIcons = {
    'Hari Ini': Icons.today_outlined,
    'Minggu Ini': Icons.date_range_outlined,
    'Bulan Ini': Icons.calendar_month_outlined,
    'Tahun Ini': Icons.event_note_outlined,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Laporan pendapatan dihitung server dari tabel transaksi yang sudah dibayar.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    final data = await ApiService.getOperatorRevenue();
    if (!mounted) return;
    setState(() {
      _rev = data;
      _loadFailed = data == null;
      _loading = false;
      if (data != null) _updatedAt = DateTime.now();
    });
  }

  /// Ekspor laporan keuangan (KF06): server menyusun berkas, aplikasi menyimpannya.
  /// Web: langsung terunduh. Android/iOS: lembar bagikan (pilih "Simpan ke Berkas / Drive").
  Future<void> _exportReport() async {
    if (_exporting) return;
    HapticFeedback.lightImpact();
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      final file = await ApiService.downloadRevenueExport(
        period: _periodKeys[_selectedExportPeriod] ?? 'today',
        format: _exportFormat,
      );
      if (!file.ok) {
        message = file.error ?? 'Gagal mengekspor laporan.';
      } else {
        final outcome = await saveFile(
          bytes: file.bytes!,
          fileName: file.fileName,
          mimeType: _exportFormat == 'csv' ? 'text/csv' : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
        switch (outcome) {
          case SaveOutcome.downloaded:
            message = 'Laporan ${file.fileName} berhasil diunduh.';
          case SaveOutcome.sharedSheet:
            message = 'Pilih "Simpan ke Berkas" atau Drive untuk menyimpan laporan.';
          case SaveOutcome.failed:
            message = 'Laporan berhasil dibuat tetapi gagal disimpan di perangkat ini.';
        }
      }
    } catch (_) {
      message = 'Gagal mengekspor laporan. Coba lagi.';
    }
    if (mounted) setState(() => _exporting = false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------- data ----------
  Map<String, dynamic> get _summary => _rev?['summary'] is Map ? Map<String, dynamic>.from(_rev!['summary'] as Map) : <String, dynamic>{};
  List<Map<String, dynamic>> get _top => _rev?['top_products'] is List
      ? (_rev!['top_products'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];
  Map<String, dynamic> get _topPeriod => _rev?['top_products_period'] is Map ? Map<String, dynamic>.from(_rev!['top_products_period'] as Map) : <String, dynamic>{};

  /// "#VM001" dari data mesin di server (kosong bila belum ada).
  String get _kioskId {
    final code = (_rev?['machine'] is Map ? (_rev!['machine'] as Map)['code'] : null)?.toString() ?? '';
    if (code.isEmpty) return '';
    return code.startsWith('#') ? code : '#$code';
  }

  String get _topMonthName {
    final l = _topPeriod['label']?.toString();
    return (l != null && l.isNotEmpty) ? l : _months[DateTime.now().month - 1];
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

  String _updateText() {
    final t = _updatedAt;
    if (t == null) return '-';
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} WIB';
  }

  @override
  Widget build(BuildContext context) {
    return OperatorTheme(
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: AppColors.header,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        child: Scaffold(
          backgroundColor: const Color(0xFFF8F9FA),
          body: Column(
            children: [
              _buildAppBar(),
              Expanded(
                child: RefreshIndicator(
                  color: OpColors.orange,
                  onRefresh: _load,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        OpReveal(index: 0, child: _buildHeader()),
                        const SizedBox(height: 20),
                        OpReveal(index: 1, child: _buildTodayCard()),
                        const SizedBox(height: 14),
                        OpReveal(
                          index: 2,
                          child: Row(
                            children: [
                              Expanded(child: _buildSubRevenueCard('Minggu Ini', _rp((_summary['this_week'] as num?) ?? 0), Icons.date_range_outlined)),
                              const SizedBox(width: 14),
                              Expanded(child: _buildSubRevenueCard('Bulan Ini', _rp((_summary['this_month'] as num?) ?? 0), Icons.calendar_month_outlined)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        // Kartu tren: widget yang SAMA dengan Dashboard (tampilan & efek persis sama)
                        OpReveal(index: 3, child: SalesTrendCard(trends: _rev?['trends'], loading: _loading, onTargetsChanged: _load)),
                        const SizedBox(height: 28),
                        OpReveal(index: 4, child: _buildTopSection()),
                        const SizedBox(height: 24),
                        OpReveal(index: 5, child: _buildOrdersLink()),
                        const SizedBox(height: 14),
                        OpReveal(index: 6, child: _buildExportCard()),
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: OperatorBottomNav(
            currentIndex: 2,
            onTap: (index) {
              if (index == 0) {
                Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const DashboardScreen(), transitionDuration: Duration.zero));
              } else if (index == 1) {
                Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const InventoryScreen(), transitionDuration: Duration.zero));
              }
            },
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // App bar
  // =========================================================================
  Widget _buildAppBar() {
    return Container(
      color: AppColors.header,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.black87),
                onPressed: () => Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const DashboardScreen(), transitionDuration: Duration.zero)),
              ),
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
                    const Text('PENDAPATAN', style: TextStyle(fontSize: 9, color: Colors.black54, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.notifications_outlined, color: Color(0xFFD84315), size: 28),
                onPressed: () => CriticalStockSheet.show(context),
              ),
              InkWell(
                onTap: () => Navigator.push(
                  context,
                  PageRouteBuilder(
                    pageBuilder: (c, a1, a2) => const ProfileOperatorScreen(),
                    transitionsBuilder: (c, anim, a2, child) => SlideTransition(
                      position: anim.drive(Tween(begin: const Offset(1.0, 0.0), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic))),
                      child: child,
                    ),
                  ),
                ),
                child: const CircleAvatar(backgroundColor: Color(0xFF8D3B00), radius: 16, child: Icon(Icons.person, color: Colors.white, size: 18)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // Header + kartu ringkasan
  // =========================================================================
  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: const Color(0xFFE6F8EE), borderRadius: BorderRadius.circular(12)),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LiveDot(),
                  SizedBox(width: 6),
                  Text('SINKRONISASI REAL-TIME', style: TextStyle(color: Color(0xFF00A650), fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.access_time_rounded, color: Color(0xFF8D3B00), size: 15),
                const SizedBox(width: 4),
                Text('Update: ${_updateText()}', style: const TextStyle(color: Colors.black87, fontSize: 11, fontWeight: FontWeight.w700)),
                InkWell(
                  onTap: _load,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: _loading
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF8D3B00)))
                        : const Icon(Icons.refresh_rounded, size: 16, color: Color(0xFF8D3B00)),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text('Laporan Pendapatan', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C), height: 1.1)),
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(Icons.storefront_outlined, size: 16, color: Color(0xFF8D3B00)),
            const SizedBox(width: 6),
            Text(_kioskId.isEmpty ? 'Penjualan kios' : 'Penjualan $_kioskId', style: const TextStyle(color: Colors.black54, fontSize: 13.5, fontWeight: FontWeight.w500)),
          ],
        ),
      ],
    );
  }

  Widget _buildTodayCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white, Color(0xFFFFF3EA)]),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 15, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.payments_outlined, color: Color(0xFFD84315), size: 18),
              SizedBox(width: 8),
              Text('Pendapatan Hari Ini', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF8D3B00))),
            ],
          ),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            key: ValueKey(_summary['today']),
            tween: Tween(begin: 0, end: ((_summary['today'] as num?) ?? 0).toDouble()),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(_rp(v), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C), height: 1.05)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubRevenueCard(String title, String amount, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFFD84315), size: 16),
              const SizedBox(width: 6),
              Flexible(child: Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF8D3B00)))),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(amount, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // Makanan terlaris bulan ini
  // =========================================================================
  Widget _buildTopSection() {
    final monthTotal = ((_topPeriod['total_revenue'] as num?) ?? 0).toDouble();
    final topSum = _top.fold<double>(0, (a, e) => a + ((e['total_revenue'] as num?) ?? 0).toDouble());
    final denom = monthTotal > 0 ? monthTotal : topSum;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Makanan Terlaris Bulan Ini', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
        const SizedBox(height: 3),
        Text('Berdasarkan total pendapatan penjualan $_topMonthName', style: const TextStyle(color: Colors.black54, fontSize: 11)),
        const SizedBox(height: 14),
        if (_loading)
          const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
        else if (_loadFailed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Column(children: [
                const Text('Laporan tidak dapat dimuat.', style: TextStyle(color: Colors.black54)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _load, child: const Text('Coba Lagi')),
              ]),
            ),
          )
        else if (_top.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('Belum ada penjualan bulan ini.', style: TextStyle(color: Colors.black54))))
        else
          ...List.generate(_top.length, (i) {
            final t = _top[i];
            final rev = ((t['total_revenue'] as num?) ?? 0).toDouble();
            final share = denom <= 0 ? 0.0 : (rev / denom).clamp(0.0, 1.0).toDouble();
            final name = t['product_name']?.toString() ?? '-';
            return _buildTopProductItem(
              name,
              '${t['total_sold']} porsi • ${_rp((t['price'] as num?) ?? 0)}/porsi',
              _rp(rev),
              share,
              '${(share * 100).round()}% total',
              FoodImages.resolve(name, t['image_url']?.toString() ?? ''),
              progressColor: i == 0 ? const Color(0xFFFF6A13) : const Color(0xFF16A34A),
              delay: i,
            );
          }),
      ],
    );
  }

  Widget _buildTopProductItem(String title, String sub, String revenue, double progress, String percentage, String imgPath,
      {Color progressColor = const Color(0xFFFF6A13), int delay = 0}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Row(
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: AppImage(assetPath: imgPath, width: 60, height: 60, fit: BoxFit.cover, placeholderLabel: title)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: Color(0xFF1E1E2C)))),
                    const SizedBox(width: 6),
                    Text(revenue, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF1E1E2C))),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black54, fontSize: 11))),
                    const SizedBox(width: 6),
                    Text(percentage, style: TextStyle(color: progressColor, fontSize: 10, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 8),
                // bar progres tumbuh dengan animasi
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: progress),
                  duration: Duration(milliseconds: 800 + delay * 120),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: v, backgroundColor: const Color(0xFFE8EEFE), valueColor: AlwaysStoppedAnimation(progressColor), minHeight: 5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // Pantau transaksi
  // =========================================================================
  Widget _buildOrdersLink() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OperatorOrdersScreen())),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFFFF0E3), borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.receipt_long_rounded, color: Color(0xFFD84315)),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pantau Semua Transaksi', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                    SizedBox(height: 3),
                    Text('Status pembayaran & pesanan, cari, dan filter', style: TextStyle(fontSize: 10.5, color: Colors.black54)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.black45),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // Export Excel / CSV
  // =========================================================================
  Widget _buildExportCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 15, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFB8F5DC), borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.table_chart_outlined, color: Color(0xFF047857)),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Export Laporan ke Excel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                    SizedBox(height: 3),
                    Text('Format berkas .xlsx atau .csv sertifikasi pembukuan lengkap', style: TextStyle(fontSize: 10, color: Colors.black54, height: 1.3)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text('PILIHAN PERIODE EKSPOR', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF8D3B00), letterSpacing: 0.6)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _buildExportPeriodButton('Hari Ini')),
            const SizedBox(width: 12),
            Expanded(child: _buildExportPeriodButton('Minggu Ini')),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _buildExportPeriodButton('Bulan Ini')),
            const SizedBox(width: 12),
            Expanded(child: _buildExportPeriodButton('Tahun Ini')),
          ]),
          const SizedBox(height: 18),
          const Text('FORMAT BERKAS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF8D3B00), letterSpacing: 0.6)),
          const SizedBox(height: 12),
          Row(children: [
            _formatChip('xlsx', 'Excel (.xlsx)', Icons.grid_on_rounded),
            const SizedBox(width: 12),
            _formatChip('csv', 'CSV (.csv)', Icons.description_outlined),
          ]),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            child: Container(
              key: ValueKey(_exportFormat),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFFF4F5FF), borderRadius: BorderRadius.circular(12)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFF475069)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _exportFormat == 'xlsx'
                          ? 'Berisi tanggal, hari, bulan, tahun, jam, menu, slot, status & total dalam tabel berwarna, plus rekap harian & menu.'
                          : 'Satu tabel lengkap (tanggal, hari, bulan, tahun, jam, menu, status, total) — rapi saat dibuka di Excel.',
                      style: const TextStyle(fontSize: 10, color: Color(0xFF475069), height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          // Tombol download
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: const Color(0xFFFF6A13).withValues(alpha: _exporting ? 0.12 : 0.32), blurRadius: 16, offset: const Offset(0, 7))],
            ),
            child: PressBounce(
              enabled: !_exporting,
              child: ElevatedButton(
              onPressed: _exporting ? null : _exportReport,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF6A13),
                disabledBackgroundColor: const Color(0xFFFFB38A),
                minimumSize: const Size(double.infinity, 54),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeOutCubic,
                child: _exporting
                    ? const SizedBox(key: ValueKey('busy'), width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : Row(
                        key: const ValueKey('idle'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.download_rounded, color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            _exportFormat == 'csv' ? 'Download File CSV Sekarang' : 'Download File Excel Sekarang',
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _formatChip(String value, String label, IconData icon) {
    final selected = _exportFormat == value;
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _exportFormat = value);
        },
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE3F8EC) : const Color(0xFFF1F2FD),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? const Color(0xFF16A34A) : Colors.transparent, width: 1.4),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: selected ? const Color(0xFF047857) : Colors.black54),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: selected ? const Color(0xFF047857) : Colors.black87)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExportPeriodButton(String label) {
    final isSelected = _selectedExportPeriod == label;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedExportPeriod = label);
      },
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFE6D0) : const Color(0xFFF1F2FD),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? const Color(0xFFFF6A13) : Colors.transparent, width: 1.4),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeOutCubic,
              child: Icon(
                isSelected ? Icons.check_circle_outline_rounded : (_periodIcons[label] ?? Icons.calendar_today_outlined),
                key: ValueKey(isSelected),
                size: 16,
                color: isSelected ? const Color(0xFFD84315) : Colors.black54,
              ),
            ),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: isSelected ? const Color(0xFFD84315) : Colors.black87)),
          ],
        ),
      ),
    );
  }
}

/// Titik hijau berdenyut untuk lencana "sinkronisasi real-time".
class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 12,
      height: 12,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_c.value);
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 6 + 6 * t,
                height: 6 + 6 * t,
                decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF00C853).withValues(alpha: 0.35 * (1 - t))),
              ),
              Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF00C853), shape: BoxShape.circle)),
            ],
          );
        },
      ),
    );
  }
}
