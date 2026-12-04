import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/receipt/file_exporter.dart';
import '../../core/services/api_service.dart';
import '../../widgets/app_image.dart';
import 'dashboard_screen.dart';
import 'inventory_screen.dart';
import 'widgets/notification_sheet.dart';
import 'operator_orders_screen.dart';
import 'profile_operator_screen.dart';
import '../../core/theme/app_colors.dart';

class RevenueScreen extends StatefulWidget {
  const RevenueScreen({super.key});

  @override
  State<RevenueScreen> createState() => _RevenueScreenState();
}

class _RevenueScreenState extends State<RevenueScreen> {
  int _selectedTrend = 0; // 0: Hari, 1: Minggu, 2: Bulan
  String _selectedExportPeriod = 'Hari Ini';
  String _exportFormat = 'xlsx'; // xlsx | csv
  bool _exporting = false;
  
  Map<String, dynamic>? _rev;
  bool _loading = true;
  bool _loadFailed = false;
  DateTime? _updatedAt;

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

  static const _periodKeys = {
    'Hari Ini': 'today',
    'Minggu Ini': 'week',
    'Bulan Ini': 'month',
    'Tahun Ini': 'year',
  };

  /// Ekspor laporan keuangan (KF06): server menyusun berkas, aplikasi menyimpannya.
  /// Web: langsung terunduh. Android/iOS: lembar bagikan (pilih "Simpan ke Berkas / Drive").
  Future<void> _exportReport() async {
    if (_exporting) return;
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
          mimeType: _exportFormat == 'csv'
              ? 'text/csv'
              : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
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

  Widget _formatChip(String value, String label) {
    final selected = _exportFormat == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _exportFormat = value),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE8F5E9) : const Color(0xFFF8F9FA),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? const Color(0xFF2E7D32) : Colors.transparent),
          ),
          child: Center(
            child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: selected ? const Color(0xFF2E7D32) : Colors.black87)),
          ),
        ),
      ),
    );
  }

  Map<String, dynamic> get _summary =>
      _rev?['summary'] is Map ? Map<String, dynamic>.from(_rev!['summary'] as Map) : <String, dynamic>{};
  List<Map<String, dynamic>> get _top => _rev?['top_products'] is List
      ? (_rev!['top_products'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  Map<String, dynamic>? get _dashLike => _rev == null ? null : {'trends': _rev!['trends']};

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

  String _rpShort(num v) {
    if (v >= 1000000) return 'Rp${(v / 1000000).toStringAsFixed(v >= 10000000 ? 0 : 1)}jt';
    if (v >= 1000) return 'Rp${(v / 1000).round()}k';
    return 'Rp${v.round()}';
  }

  /// Bentuk data grafik dari /dashboard/operator -> trends (0 harian, 1 mingguan, 2 bulanan).
  Map<int, Map<String, dynamic>> get _trendData {
    final raw = _dashLike?['trends'];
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
          'labels': <String>['-'],
          'values': <double>[0.0],
          'peak': '-',
          'current': 'Rp0',
        };
      }
      final labels = List<String>.from((t['labels'] as List).map((e) => e.toString()));
      final vals = (t['values'] as List).map((e) => (e as num).toDouble()).toList();
      final maxV = vals.isEmpty ? 0.0 : vals.reduce((a, b) => a > b ? a : b);
      final norm = vals.map((v) => maxV <= 0 ? 0.02 : (v / maxV).clamp(0.02, 1.0).toDouble()).toList();
      final peak = t['peak'];
      return {
        'title': t['title']?.toString() ?? '',
        'avg': '${_rp((t['average'] as num?) ?? 0)}${t['unit'] ?? ''}',
        'labels': labels,
        'values': norm,
        'peak': peak is Map ? '${peak['label']} (${_rpShort((peak['value'] as num?) ?? 0)})' : '-',
        'current': _rpShort((t['current'] as num?) ?? 0),
      };
    }

    return {0: build(0), 1: build(1), 2: build(2)};
  }


  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: AppColors.header,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: Column(
          children: [
            // ==========================================
            // 1. App Bar Dengan Header Menyatu Penuh
            // ==========================================
            Container(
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
                        onPressed: () => showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (c) => const NotificationSheet()),
                      ),
                      InkWell(
                        onTap: () => Navigator.push(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const ProfileOperatorScreen(), transitionsBuilder: (c, anim, a2, child) => SlideTransition(position: anim.drive(Tween(begin: const Offset(1.0, 0.0), end: Offset.zero).chain(CurveTween(curve: Curves.easeInOut))), child: child))),
                        child: const CircleAvatar(backgroundColor: Color(0xFF8D3B00), radius: 16, child: Icon(Icons.person, color: Colors.white, size: 18)),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ==========================================
            // 2. Konten Scroll
            // ==========================================
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // --- HEADER & SINKRONISASI ---
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(12)),
                            child: const Row(
                              children: [
                                Icon(Icons.circle, color: Color(0xFF00C853), size: 6),
                                SizedBox(width: 6),
                                Text('SINKRONISASI REAL-TIME', style: TextStyle(color: Color(0xFF00C853), fontSize: 9, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              const Icon(Icons.access_time, color: Color(0xFF8D3B00), size: 14),
                              const SizedBox(width: 4),
                              Text('Update: ${_updatedAt == null ? '-' : '${_updatedAt!.hour.toString().padLeft(2, '0')}:${_updatedAt!.minute.toString().padLeft(2, '0')}'}', style: const TextStyle(color: Colors.black87, fontSize: 11, fontWeight: FontWeight.bold)),
                              IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.refresh, size: 16, color: Color(0xFF8D3B00)), onPressed: _load),
                            ],
                          )
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Text('Laporan Pendapatan', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                      const SizedBox(height: 4),
                      const Row(
                        children: [
                          Icon(Icons.storefront, size: 16, color: Color(0xFF8D3B00)),
                          SizedBox(width: 6),
                          Text('Penjualan kios', style: TextStyle(color: Colors.black54, fontSize: 14)),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // --- KARTU PENDAPATAN HARI INI ---
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white, Color(0xFFFFF6EE)]),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 15, offset: const Offset(0, 6))],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.payments_outlined, color: Color(0xFFD84315), size: 20),
                                SizedBox(width: 8),
                                Text('Pendapatan Hari Ini', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF8D3B00))),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(_rp((_summary['today'] as num?) ?? 0), style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // --- KARTU MINGGU & BULAN ---
                      Row(
                        children: [
                          Expanded(child: _buildSubRevenueCard('Minggu Ini', _rp((_summary['this_week'] as num?) ?? 0), Icons.date_range_outlined)),
                          const SizedBox(width: 16),
                          Expanded(child: _buildSubRevenueCard('Bulan Ini', _rp((_summary['this_month'] as num?) ?? 0), Icons.calendar_month_outlined)),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // --- GRAFIK TREN PENJUALAN ---
                      _buildSalesChartSection(),
                      const SizedBox(height: 32),

                      // --- DAFTAR MAKANAN TERLARIS ---
                      const Text('Makanan Terlaris', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                      const SizedBox(height: 4),
                      const Text('Berdasarkan total pendapatan pesanan yang sudah dibayar', style: TextStyle(color: Colors.black54, fontSize: 11)),
                      const SizedBox(height: 16),
                      
                      if (_loading)
                        const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
                      else if (_loadFailed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: Column(children: [
                            const Text('Laporan tidak dapat dimuat.', style: TextStyle(color: Colors.black54)),
                            const SizedBox(height: 8),
                            OutlinedButton(onPressed: _load, child: const Text('Coba Lagi')),
                          ])),
                        )
                      else if (_top.isEmpty)
                        const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('Belum ada penjualan.', style: TextStyle(color: Colors.black54))))
                      else
                        ...List.generate(_top.length, (i) {
                          final t = _top[i];
                          final totalRev = _top.fold<num>(0, (a, e) => a + ((e['total_revenue'] as num?) ?? 0));
                          final share = totalRev <= 0 ? 0.0 : (((t['total_revenue'] as num?) ?? 0) / totalRev).toDouble();
                          return _buildTopProductItem(
                            t['product_name']?.toString() ?? '-',
                            '${t['total_sold']} porsi • ${_rp((t['price'] as num?) ?? 0)}/porsi',
                            _rp((t['total_revenue'] as num?) ?? 0),
                            share.clamp(0.0, 1.0).toDouble(),
                            '${(share * 100).round()}% dari 5 teratas',
                            t['image_url']?.toString() ?? '',
                            progressColor: i == 0 ? const Color(0xFFFF6B00) : Colors.green,
                          );
                        }),
                      const SizedBox(height: 32),

                      // --- PEMANTAUAN TRANSAKSI (KF06) ---
                      Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OperatorOrdersScreen())),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(12)),
                                  child: const Icon(Icons.receipt_long_rounded, color: Color(0xFFD84315)),
                                ),
                                const SizedBox(width: 16),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Pantau Semua Transaksi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                      SizedBox(height: 4),
                                      Text('Status pembayaran & pesanan, cari, dan filter', style: TextStyle(fontSize: 10.5, color: Colors.black54)),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right_rounded, color: Colors.black45),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // --- KOTAK EKSPOR EXCEL ---
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 15, offset: const Offset(0, 6))],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(12)),
                                  child: const Icon(Icons.calculate_outlined, color: Color(0xFF2E7D32)),
                                ),
                                const SizedBox(width: 16),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Export Laporan ke Excel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                      SizedBox(height: 4),
                                      Text('Format berkas .xlsx atau .csv sertifikasi pembukuan lengkap', style: TextStyle(fontSize: 10, color: Colors.black54)),
                                    ],
                                  ),
                                )
                              ],
                            ),
                            const SizedBox(height: 20),
                            const Text('PILIHAN PERIODE EKSPOR', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF8D3B00), letterSpacing: 0.5)),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(child: _buildExportPeriodButton('Hari Ini')),
                                const SizedBox(width: 12),
                                Expanded(child: _buildExportPeriodButton('Minggu Ini')),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(child: _buildExportPeriodButton('Bulan Ini')),
                                const SizedBox(width: 12),
                                Expanded(child: _buildExportPeriodButton('Tahun Ini')),
                              ],
                            ),
                            const SizedBox(height: 16),
                            const Text('FORMAT BERKAS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF8D3B00), letterSpacing: 0.5)),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                _formatChip('xlsx', 'Excel (.xlsx)'),
                                const SizedBox(width: 12),
                                _formatChip('csv', 'CSV (.csv)'),
                              ],
                            ),
                            const SizedBox(height: 24),

                            // Tombol Download Gradient
                            ElevatedButton(
                              onPressed: _exporting ? null : _exportReport,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFF6B00),
                                minimumSize: const Size(double.infinity, 54),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                elevation: 0,
                              ),
                              child: _exporting
                                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.download_rounded, color: Colors.white, size: 20),
                                        const SizedBox(width: 8),
                                        Text(
                                          _exportFormat == 'csv' ? 'Download File CSV Sekarang' : 'Download File Excel Sekarang',
                                          style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                            )
                          ],
                        ),
                      ),
                      const SizedBox(height: 80),
                    ],
                  ),
                ),
              ),
            ],
          ),
          
          // ==========================================
          // 3. Bottom Navigation Bar
          // ==========================================
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: 2, // 2 Menandakan Tab "Pendapatan" aktif
            selectedItemColor: const Color(0xFFD84315),
            unselectedItemColor: Colors.black54,
            selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            unselectedLabelStyle: const TextStyle(fontSize: 11),
            onTap: (index) {
              if (index == 0) {
                Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const DashboardScreen(), transitionDuration: Duration.zero));
              } else if (index == 1) {
                Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const InventoryScreen(), transitionDuration: Duration.zero));
              }
            },
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
              BottomNavigationBarItem(icon: Icon(Icons.inventory_2_outlined), label: 'Stok'),
              BottomNavigationBarItem(icon: Icon(Icons.show_chart), label: 'Pendapatan'),
            ],
          ),
        ),
      );
    }

  // --- WIDGET HELPER ---

  Widget _buildSubRevenueCard(String title, String amount, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFFD84315), size: 16),
              const SizedBox(width: 6),
              Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF8D3B00))),
            ],
          ),
          const SizedBox(height: 8),
          Text(amount, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
        ],
      ),
    );
  }

  Widget _buildTopProductItem(String title, String sub, String revenue, double progress, String percentage, String imgPath, {Color progressColor = const Color(0xFFFF6B00)}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))]),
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
                    Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                    Text(revenue, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(sub, style: const TextStyle(color: Colors.black54, fontSize: 11)),
                    Text(percentage, style: TextStyle(color: progressColor, fontSize: 10, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: progress, backgroundColor: const Color(0xFFE8EEFE), valueColor: AlwaysStoppedAnimation(progressColor), minHeight: 4),
                )
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildExportPeriodButton(String label) {
    bool isSelected = _selectedExportPeriod == label;
    return InkWell(
      onTap: () => setState(() => _selectedExportPeriod = label),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFE0B2) : const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? const Color(0xFFFF6B00) : Colors.transparent),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(isSelected ? Icons.check_circle : Icons.calendar_today_outlined, size: 16, color: isSelected ? const Color(0xFFD84315) : Colors.black54),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isSelected ? const Color(0xFFD84315) : Colors.black87)),
          ],
        ),
      ),
    );
  }

  // --- WIDGET CHART (Sama persis dengan animasi di Dashboard) ---
  Widget _buildSalesChartSection() {
    final currentData = _trendData[_selectedTrend]!;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 15, offset: const Offset(0, 6))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Tren Penjualan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: Text(currentData['title'], key: ValueKey(currentData['title']), style: const TextStyle(fontSize: 11, color: Colors.black54))),
                ],
              ),
              Container(
                decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(20)),
                child: Row(
                  children: [
                    _buildTrendTab('Hari', 0),
                    _buildTrendTab('Minggu', 1),
                    _buildTrendTab('Bulan', 2),
                  ],
                ),
              )
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: Text('Rata-rata: ${currentData['avg']}', key: ValueKey(currentData['avg']), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
              const SizedBox.shrink(),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 150,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
              child: Row(
                key: ValueKey(_selectedTrend),
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate((currentData['labels'] as List).length, (index) {
                  final labels = currentData['labels'] as List<String>;
                  final values = currentData['values'] as List<double>;
                  final isLast = index == labels.length - 1;
                  final isPeak = !isLast && values[index] >= 1.0 && (currentData['peak'] != '-');
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if(isLast) Text(currentData['current'].split(' ').first, style: const TextStyle(fontSize: 10, color: Color(0xFFD84315), fontWeight: FontWeight.bold)),
                      
                      const SizedBox(height: 4),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.easeOut,
                        width: 30,
                        height: 100 * values[index], 
                        decoration: BoxDecoration(color: isLast ? const Color(0xFFFF6B00) : (isPeak ? const Color(0xFF1E293B) : const Color(0xFFD6E4FF)), borderRadius: BorderRadius.circular(6)),
                      ),
                      const SizedBox(height: 8),
                      Text(labels[index], style: TextStyle(fontSize: 10, fontWeight: isLast ? FontWeight.bold : FontWeight.normal, color: isLast ? const Color(0xFFFF6B00) : Colors.black54)),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Row(
              key: ValueKey(_selectedTrend),
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Row(children: [const Icon(Icons.circle, size: 10, color: Color(0xFF1E293B)), const SizedBox(width: 4), Text('Puncak: ${currentData['peak']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))]),
                Row(children: [const Icon(Icons.circle, size: 10, color: Color(0xFFFF6B00)), const SizedBox(width: 4), Text('${_selectedTrend==0?'Hari':'Mgg/Bln'} ini: ${currentData['current']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFD84315)))]),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildTrendTab(String title, int index) {
    bool isSelected = _selectedTrend == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedTrend = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: isSelected ? const Color(0xFF1E293B) : Colors.transparent, borderRadius: BorderRadius.circular(20)),
        child: Text(title, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : Colors.black54)),
      ),
    );
  }
}