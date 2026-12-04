import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/api_service.dart';
import '../../widgets/app_image.dart';
import 'widgets/notification_sheet.dart'; 
import 'profile_operator_screen.dart'; 
import 'inventory_screen.dart'; 
import '../../core/theme/app_colors.dart';
import 'revenue_screen.dart'; // Tambahan Import Pendapatan

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedTrend = 0; 
  
  Map<String, dynamic>? _dashData;
  Map<String, dynamic>? _operator;
  List<Map<String, dynamic>> _alerts = [];
  bool _loading = true;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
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

  String _rpShort(num v) {
    if (v >= 1000000) return 'Rp${(v / 1000000).toStringAsFixed(v >= 10000000 ? 0 : 1)}jt';
    if (v >= 1000) return 'Rp${(v / 1000).round()}k';
    return 'Rp${v.round()}';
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

  Map<String, dynamic> get _summary =>
      _dashData?['summary'] is Map ? Map<String, dynamic>.from(_dashData!['summary'] as Map) : <String, dynamic>{};
  Map<String, dynamic> get _machine =>
      _dashData?['machine'] is Map ? Map<String, dynamic>.from(_dashData!['machine'] as Map) : <String, dynamic>{};
  List<Map<String, dynamic>> get _soldToday => (_dashData?['sold_today'] is List)
      ? (_dashData!['sold_today'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            backgroundColor: AppColors.header, // #EAEDFF opacity 85%
            pinned: true,
            elevation: 0,
            automaticallyImplyLeading: false,
            systemOverlayStyle: const SystemUiOverlayStyle(
              statusBarColor: AppColors.header,
              statusBarIconBrightness: Brightness.dark,
              statusBarBrightness: Brightness.light,
            ),
            title: Row(
              children: [
                Image.asset('assets/images/logo.jpeg', height: 32, errorBuilder: (context, error, stackTrace) => const Icon(Icons.local_fire_department, color: Colors.orange, size: 32)),
                const SizedBox(width: 8),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('HotPay', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                        SizedBox(width: 4),
                        Icon(Icons.circle, color: Colors.green, size: 8),
                      ],
                    ),
                    Text('DASHBOARD OPERATOR', style: TextStyle(fontSize: 9, color: Colors.black54, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
            actions: [
              Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.notifications_outlined, color: Color(0xFFD84315), size: 28), 
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => const NotificationSheet(),
                      ).then((_) => _load()); // badge ikut diperbarui setelah notifikasi dibaca
                    }
                  ),
                  // Badge = jumlah notifikasi tersimpan yang belum dibaca (termasuk yang tertunda)
                  if (_unreadNotifications > 0)
                  Positioned(
                    top: 6,
                    right: 4,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
                      child: Text(
                        _unreadNotifications > 99 ? '99+' : '$_unreadNotifications',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    ),
                  )
                ],
              ),
              InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    PageRouteBuilder(
                      pageBuilder: (context, animation, secondaryAnimation) => const ProfileOperatorScreen(),
                      transitionsBuilder: (context, animation, secondaryAnimation, child) {
                        return SlideTransition(
                          position: animation.drive(Tween(begin: const Offset(1.0, 0.0), end: Offset.zero).chain(CurveTween(curve: Curves.easeInOut))),
                          child: child,
                        );
                      },
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(30),
                child: const Padding(
                  padding: EdgeInsets.only(right: 16.0, left: 8.0),
                  child: CircleAvatar(
                    backgroundColor: Color(0xFF8D3B00),
                    child: Icon(Icons.person, color: Colors.white),
                  ),
                ),
              )
            ],
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Halo ${(_operator?['name']?.toString() ?? 'Operator').split(' ').first}! 👋', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(Icons.storefront, size: 16, color: Colors.orange.shade800),
                              const SizedBox(width: 4),
                              Text(_machine['location']?.toString() ?? 'HotPay', style: TextStyle(color: Colors.black54, fontSize: 13)),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade200)),
                        child: Row(
                          children: [
                            Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            const Text('Online', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          ],
                        ),
                      )
                    ],
                  ),
                  const SizedBox(height: 24),
                  _buildMachineStatusCard(),
                  const SizedBox(height: 16),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: 1.5,
                    children: [
                      _buildStatCard('Pendapatan Hari Ini', _rp((_summary['revenue_today'] as num?) ?? 0), Icons.payments, Colors.orange.shade50, Colors.orange.shade800),
                      _buildStatCard('Total Transaksi', '${_summary['total_transactions'] ?? 0} Trx', Icons.receipt_long, Colors.blue.shade50, Colors.blue.shade800),
                      _buildStatCard('Stok Tersisa', '${_summary['stock_remaining'] ?? 0}/${_summary['stock_total'] ?? 0} Porsi', Icons.inventory_2, Colors.purple.shade50, Colors.purple.shade800),
                      _buildStatCard('Terlaris Hari ini', _summary['top_seller']?.toString() ?? '-', Icons.fastfood, Colors.green.shade50, Colors.green.shade800),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_alerts.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: const Color(0xFFFFE0B2), borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, color: Color(0xFFE65100), size: 32),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${(_alerts.first['is_out_of_stock'] == true) ? 'STOK HABIS' : 'STOK MENIPIS'}   Slot ${_alerts.first['slot_code']}'
                                '${_alerts.length > 1 ? '  (+${_alerts.length - 1} lainnya)' : ''}',
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFE65100)),
                              ),
                              Text('${_alerts.first['product_name']} tersisa ${_alerts.first['stock_qty']} porsi', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
                            ],
                          ),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (context, anim1, anim2) => const InventoryScreen(), transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero)),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3E2723), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                          child: const Text('Lihat Stok', style: TextStyle(color: Colors.white, fontSize: 12)),
                        )
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildSalesChartSection(),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Makanan Terjual Hari Ini', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(12)),
                        child: Text('${_soldToday.length} Menu Aktif', style: TextStyle(fontSize: 10, color: Colors.blue, fontWeight: FontWeight.bold)),
                      )
                    ],
                  ),
                  const SizedBox(height: 16),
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
                    const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('Belum ada menu terpasang di mesin.', style: TextStyle(color: Colors.black54))))
                  else
                    ..._soldToday.map((f) => _buildFoodItem(
                          f['product_name']?.toString() ?? '-',
                          '${f['sold']} porsi terjual • Slot ${f['slot_code']}',
                          _rp((f['revenue'] as num?) ?? 0),
                          f['image_url']?.toString() ?? '',
                          f['is_low'] != true,
                          f['stock_qty'] == 0 ? 'Habis' : (f['is_low'] == true ? 'Perlu Restok' : 'Sisa ${f['stock_qty']} porsi'),
                        )),
                  const SizedBox(height: 80), 
                ],
              ),
            ),
          ),
        ],
      ),
      
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 0, 
        selectedItemColor: const Color(0xFFD84315),
        unselectedItemColor: Colors.black54,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        unselectedLabelStyle: const TextStyle(fontSize: 11),
        onTap: (index) {
          if (index == 1) {
            Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (context, anim1, anim2) => const InventoryScreen(), transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero));
          } else if (index == 2) {
            Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (context, anim1, anim2) => const RevenueScreen(), transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero));
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.inventory_2_outlined), label: 'Stok'),
          BottomNavigationBarItem(icon: Icon(Icons.show_chart), label: 'Pendapatan'),
        ],
      ),
    );
  }

  // --- WIDGET HELPER BAWAH ---

  Widget _buildMachineStatusCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), spreadRadius: 0, blurRadius: 12, offset: const Offset(0, 4))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text('Kios ${_machine['id'] ?? ''}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 8),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.greenAccent.shade100, borderRadius: BorderRadius.circular(8)), child: Text(_machine['status']?.toString() == 'ONLINE' ? 'ONLINE' : 'OFFLINE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green)))
                ],
              ),
              IconButton(icon: const Icon(Icons.sync, color: Colors.black54), onPressed: _load, tooltip: 'Muat ulang'),
            ],
          ),
          const SizedBox(height: 4),
          Text(_machine['location']?.toString() ?? '-', style: TextStyle(color: Colors.black54, fontSize: 12)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildMiniStatus(Icons.thermostat, 'SUHU TARGET', '${_machine['target_temperature'] ?? '-'}°C', 'Target', Colors.orange.shade50, Colors.orange.shade800)),
              const SizedBox(width: 12),
              Expanded(child: _buildMiniStatus(Icons.wifi, 'KONEKSI', _machine['status']?.toString() == 'ONLINE' ? 'Online' : 'Offline', 'Mesin', Colors.blue.shade50, Colors.blue.shade800)),
            ],
          ),
          const SizedBox(height: 12),
          Text('Terakhir terhubung: ${_lastSeenText()}', style: TextStyle(fontSize: 10, color: Colors.black38)),
        ],
      ),
    );
  }

  Widget _buildMiniStatus(IconData icon, String title, String value, String sub, Color bgColor, Color iconColor) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(8)), child: Icon(icon, color: iconColor, size: 20)),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.black54)),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 4),
                  Text(sub, style: TextStyle(fontSize: 10, color: iconColor, fontWeight: FontWeight.bold)),
                ],
              )
            ],
          )
        ],
      ),
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color bgColor, Color iconColor, {String subtitle = ''}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), spreadRadius: 0, blurRadius: 12, offset: const Offset(0, 4))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.bold)),
              Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle), child: Icon(icon, size: 14, color: iconColor)),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              if (subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(fontSize: 10, color: Colors.black54)),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildSalesChartSection() {
    final currentData = _trendData[_selectedTrend]!;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), spreadRadius: 0, blurRadius: 12, offset: const Offset(0, 4))]),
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
                        decoration: BoxDecoration(color: isLast ? const Color(0xFFFF6B00) : (isPeak ? const Color(0xFF1E293B) : Colors.blue.shade100), borderRadius: BorderRadius.circular(6)),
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

  Widget _buildFoodItem(String title, String sub, String price, String imgPath, bool isReady, String note) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), spreadRadius: 0, blurRadius: 8, offset: const Offset(0, 2))]),
      child: Row(
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: AppImage(assetPath: imgPath, width: 60, height: 60, fit: BoxFit.cover, placeholderLabel: title)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                Text(sub, style: const TextStyle(color: Colors.black54, fontSize: 10)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: isReady ? Colors.green.shade50 : Colors.red.shade50, borderRadius: BorderRadius.circular(6)),
                      child: Row(
                        children: [
                          Icon(isReady ? Icons.circle : Icons.warning_amber, size: 8, color: isReady ? Colors.green : Colors.red),
                          const SizedBox(width: 4),
                          Text(isReady ? 'Siap Saji' : 'Sisa 2 Porsi', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: isReady ? Colors.green : Colors.red)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(note, style: TextStyle(fontSize: 9, color: isReady ? Colors.black54 : Colors.red, fontWeight: isReady ? FontWeight.normal : FontWeight.bold)),
                  ],
                )
              ],
            ),
          ),
          Text(price, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        ],
      ),
    );
  }
}