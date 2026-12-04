import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/api_service.dart';
import '../../widgets/app_image.dart';
import 'dashboard_screen.dart';
import 'revenue_screen.dart'; 
import 'widgets/notification_sheet.dart';
import 'profile_operator_screen.dart';
import 'widgets/quick_restock_sheet.dart'; 
import 'add_food_screen.dart'; 
import 'edit_food_screen.dart'; 
import '../../core/theme/app_colors.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  Map<String, dynamic>? _inv;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Katalog & stok langsung dari database (slot mesin + produk).
  Future<void> _load() async {
    setState(() => _loading = true);
    final data = await ApiService.getOperatorInventory();
    if (!mounted) return;
    setState(() {
      _inv = data;
      _loading = false;
    });
  }

  int _i(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;
  Map<String, dynamic> get _stats => _inv?['stats'] is Map ? Map<String, dynamic>.from(_inv!['stats'] as Map) : <String, dynamic>{};
  List<Map<String, dynamic>> get _catalog => _inv?['catalog'] is List
      ? (_inv!['catalog'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  String _rp(num v) {
    final digits = v.round().toString();
    final b = StringBuffer();
    for (var k = 0; k < digits.length; k++) {
      if (k > 0 && (digits.length - k) % 3 == 0) b.write('.');
      b.write(digits[k]);
    }
    return 'Rp$b';
  }

  Widget _itemFrom(Map<String, dynamic> c) {
    final stock = _i(c['stock_qty']);
    final cap = _i(c['capacity']) == 0 ? 1 : _i(c['capacity']);
    final st = c['status']?.toString() ?? 'aman';
    return _buildInventoryItem(
      raw: c,
      title: c['product_name']?.toString() ?? '-',
      price: _rp((c['price'] as num?) ?? 0),
      slot: 'SLOT ${c['slot_code']}',
      currentStock: stock,
      maxStock: cap,
      temp: '${c['temperature'] ?? '-'}°C',
      status: st == 'habis' ? 'Habis' : (st == 'hampir_habis' ? 'Stock terbatas' : 'Tersedia'),
      statusColor: st == 'habis' ? const Color(0xFFD32F2F) : (st == 'hampir_habis' ? const Color(0xFFD84315) : const Color(0xFF00C853)),
      desc: c['description']?.toString() ?? '',
      imgPath: c['image_url']?.toString() ?? '',
      isRestockCepat: st == 'hampir_habis',
      isHabis: st == 'habis',
    );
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
            // 1. APP BAR DENGAN BACKGROUND HEADER MENYATU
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
                            const Text('STOK MAKANAN', style: TextStyle(fontSize: 9, color: Colors.black54, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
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
            // 2. KONTEN UTAMA
            // ==========================================
            Expanded(
              child: CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Manajemen Stok', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(12)),
                                  child: const Row(children: [Icon(Icons.circle, color: Color(0xFF00C853), size: 6), SizedBox(width: 4), Text('Live Sync', style: TextStyle(color: Color(0xFF00C853), fontSize: 9, fontWeight: FontWeight.bold))]),
                                )
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text('Monitoring porsi makanan hangat & riwayat slot vending', style: TextStyle(color: Colors.black54, fontSize: 12)),
                            const SizedBox(height: 24),
                            GridView.count(
                              crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisSpacing: 16, mainAxisSpacing: 16, childAspectRatio: 1.6,
                              children: [
                                _buildStatCard('Total Varian', '${_i(_stats['total_variants'])}', ' Menu', Icons.restaurant, const Color(0xFFFFF3E0), const Color(0xFFD84315), Colors.white),
                                _buildStatCard('Total Stok', '${_i(_stats['total_stock'])}', ' / ${_i(_stats['max_stock'])} porsi', Icons.inventory_2_outlined, const Color(0xFFE8EEFE), const Color(0xFF1E293B), Colors.white),
                                _buildStatCard('Hampir Habis', '${_i(_stats['almost_empty'])}', ' Varian', Icons.warning_amber_rounded, const Color(0xFFFFF0E5), const Color(0xFFD84315), const Color(0xFFFFF9F5), isAlert: true),
                                _buildStatCard('Habis Kosong', '${_i(_stats['out_of_stock'])}', ' Slot Kosong', Icons.shopping_cart_outlined, const Color(0xFFFFEBEE), const Color(0xFFD32F2F), const Color(0xFFFFF5F5), isAlert: true, isDanger: true),
                              ],
                            ),
                            const SizedBox(height: 24),
                            ElevatedButton(
                              onPressed: () {
                                Navigator.push(context, PageRouteBuilder(pageBuilder: (context, animation, secondaryAnimation) => const AddFoodScreen(), transitionsBuilder: (context, animation, secondaryAnimation, child) {
                                  return SlideTransition(position: animation.drive(Tween(begin: const Offset(1.0, 0.0), end: Offset.zero).chain(CurveTween(curve: Curves.easeInOut))), child: child);
                                })).then((_) => _load());
                              },
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2C3545), minimumSize: const Size(double.infinity, 54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
                              child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.add_circle_outline, color: Colors.white, size: 20), SizedBox(width: 8), Text('+ Tambah Makanan Baru', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold))]),
                            ),
                            const SizedBox(height: 32),
                            Row(
                              children: [
                                const Text('Katalog Aktif', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                const SizedBox(width: 8),
                                Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFE8EEFE), borderRadius: BorderRadius.circular(12)), child: const Text('6 Menu', style: TextStyle(color: Color(0xFF1E293B), fontSize: 10, fontWeight: FontWeight.bold)))
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20.0),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          if (_loading)
                            const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: CircularProgressIndicator()))
                          else if (_inv == null)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 32),
                              child: Center(
                                child: Column(children: [
                                  const Text('Data stok tidak dapat dimuat.', style: TextStyle(color: Colors.black54)),
                                  const SizedBox(height: 8),
                                  OutlinedButton(onPressed: _load, child: const Text('Coba Lagi')),
                                ]),
                              ),
                            )
                          else if (_catalog.isEmpty)
                            const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: Text('Belum ada menu terpasang di slot mesin.', style: TextStyle(color: Colors.black54))))
                          else
                            ..._catalog.map(_itemFrom),
                          const SizedBox(height: 80), 
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          
          // ==========================================
          // 3. BOTTOM NAVIGATION
          // ==========================================
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: 1, 
            selectedItemColor: const Color(0xFFD84315),
            unselectedItemColor: Colors.black54,
            selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            unselectedLabelStyle: const TextStyle(fontSize: 11),
            onTap: (index) {
              if (index == 0) {
                Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const DashboardScreen(), transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero));
              } else if (index == 2) {
                Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const RevenueScreen(), transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero));
              }
            },
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
              BottomNavigationBarItem(icon: Icon(Icons.inventory_2), label: 'Stok'), 
              BottomNavigationBarItem(icon: Icon(Icons.show_chart), label: 'Pendapatan'),
            ],
          ),
        ),
      );
    }

  // --- WIDGET HELPER ---
  Widget _buildStatCard(String title, String value, String unit, IconData icon, Color iconBg, Color iconColor, Color cardBg, {bool isAlert = false, bool isDanger = false}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: TextStyle(fontSize: 10, color: isAlert ? (isDanger ? const Color(0xFFD32F2F) : const Color(0xFFD84315)) : Colors.black87, fontWeight: FontWeight.bold)),
              Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle), child: Icon(icon, size: 14, color: iconColor)),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: isAlert ? (isDanger ? const Color(0xFFD32F2F) : const Color(0xFFD84315)) : const Color(0xFF1E1E2C))),
              Text(unit, style: TextStyle(fontSize: 10, color: isAlert ? (isDanger ? const Color(0xFFD32F2F) : const Color(0xFFD84315)) : Colors.black54, fontWeight: FontWeight.bold)),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildInventoryItem({required Map<String, dynamic> raw, required String title, required String price, required String slot, required int currentStock, required int maxStock, required String temp, required String status, required Color statusColor, required String desc, required String imgPath, bool isRestockCepat = false, bool isHabis = false}) {
    double progress = isHabis ? 0 : currentStock / maxStock;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 15, offset: const Offset(0, 5))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  ClipRRect(borderRadius: BorderRadius.circular(12), child: AppImage(assetPath: imgPath, width: 80, height: 80, fit: BoxFit.cover, placeholderLabel: title)),
                  if (isHabis) Container(width: 80, height: 80, decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(12)), child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(4)), child: const Text('HABIS', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))))),
                  if (!isHabis) Positioned(bottom: 4, right: 4, child: Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2), decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(4)), child: Row(children: [const Icon(Icons.local_fire_department, color: Color(0xFFFF6B00), size: 10), const SizedBox(width: 2), Text(temp, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold))]))),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1E1E2C), height: 1.2))),
                        Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)), child: Row(children: [Icon(Icons.circle, color: statusColor, size: 6), const SizedBox(width: 4), Text(status, style: TextStyle(color: statusColor, fontSize: 9, fontWeight: FontWeight.bold))])),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(price, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF8D3B00))),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFFFF0E5), borderRadius: BorderRadius.circular(6)), child: Text(slot, style: const TextStyle(color: Color(0xFFD84315), fontSize: 9, fontWeight: FontWeight.bold))),
                        const SizedBox(width: 8),
                        const Icon(Icons.circle, size: 4, color: Colors.grey),
                        const SizedBox(width: 8),
                        Text('$currentStock dari $maxStock porsi', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isHabis ? const Color(0xFFD32F2F) : (isRestockCepat ? const Color(0xFFD84315) : Colors.black54))),
                      ],
                    ),
                  ],
                ),
              )
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: progress, backgroundColor: const Color(0xFFE8EEFE), valueColor: AlwaysStoppedAnimation(statusColor), minHeight: 6)),
          const SizedBox(height: 12),
          Text(desc, style: const TextStyle(color: Colors.black54, fontSize: 11, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () {
                    // Navigasi ke EditFoodScreen
                    Navigator.push(context, PageRouteBuilder(pageBuilder: (context, animation, secondaryAnimation) => EditFoodScreen(product: raw), transitionsBuilder: (context, animation, secondaryAnimation, child) {
                      return SlideTransition(position: animation.drive(Tween(begin: const Offset(1.0, 0.0), end: Offset.zero).chain(CurveTween(curve: Curves.easeInOut))), child: child);
                    })).then((_) => _load());
                  },
                  icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF1E293B)),
                  label: const Text('Edit', style: TextStyle(color: Color(0xFF1E293B), fontSize: 12, fontWeight: FontWeight.bold)),
                  style: TextButton.styleFrom(backgroundColor: const Color(0xFFEEF0FF), padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    // Membuka Bottom Sheet Restok Cepat
                    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (c) => QuickRestockSheet(slots: [raw], onRestocked: _load));
                  },
                  icon: Icon(isHabis ? Icons.inventory_2_outlined : (isRestockCepat ? Icons.bolt : Icons.dashboard_customize_outlined), size: 16, color: isHabis ? Colors.white : (isRestockCepat ? Colors.white : const Color(0xFF1E1E2C))),
                  label: Text(isHabis ? 'Isi Ulang' : (isRestockCepat ? 'Restock Cepat' : 'Restok'), style: TextStyle(color: isHabis ? Colors.white : (isRestockCepat ? Colors.white : const Color(0xFF1E1E2C)), fontSize: 12, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(backgroundColor: isHabis ? const Color(0xFF2C3545) : (isRestockCepat ? const Color(0xFFFF6B00) : const Color(0xFFFFE0B2)), elevation: 0, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
            ],
          )
        ],
      ),
    );
  }
}