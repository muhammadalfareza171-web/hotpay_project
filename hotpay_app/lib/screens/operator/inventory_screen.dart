import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/operator_theme.dart';
import '../../widgets/app_image.dart';
import '../../widgets/press_bounce.dart';
import 'dashboard_screen.dart';
import 'widgets/operator_chrome.dart';
import 'widgets/op_reveal.dart';
import 'widgets/delete_menu_dialog.dart';
import '../../core/utils/menu_draft_store.dart';
import 'revenue_screen.dart'; 
import 'widgets/critical_stock_sheet.dart';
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
  List<MenuDraft> _drafts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Katalog & stok langsung dari database (slot mesin + produk).
  Future<void> _load() async {
    setState(() => _loading = true);
    final data = await ApiService.getOperatorInventory();
    final drafts = await MenuDraftStore.loadAll();
    if (!mounted) return;
    setState(() {
      _inv = data;
      _drafts = drafts;
      _loading = false;
    });
  }

  int _i(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

  /// "#VM001" untuk label di sheet restok (dari data mesin di database).
  String get _kioskId {
    final code = (_inv?['machine'] is Map ? (_inv!['machine'] as Map)['code'] : null)?.toString() ?? '';
    if (code.isEmpty) return '';
    return code.startsWith('#') ? code : '#$code';
  }
  Map<String, dynamic> get _stats => _inv?['stats'] is Map ? Map<String, dynamic>.from(_inv!['stats'] as Map) : <String, dynamic>{};
  List<Map<String, dynamic>> get _catalog => _inv?['catalog'] is List
      ? (_inv!['catalog'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  /// Jumlah menu unik di katalog; angka yang sama dipakai kartu "Total Varian".
  int get _menuCount => _catalog.map((e) => e['product_id']).toSet().length;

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
      status: c['is_active'] == false ? 'Nonaktif' : (st == 'habis' ? 'Habis' : (st == 'hampir_habis' ? 'Stock terbatas' : 'Tersedia')),
      isInactive: c['is_active'] == false,
      statusColor: st == 'habis' ? const Color(0xFFDC2626) : (st == 'hampir_habis' ? const Color(0xFFEA580C) : const Color(0xFF16A34A)),
      desc: c['description']?.toString() ?? '',
      imgPath: c['image_url']?.toString() ?? '',
      isRestockCepat: st == 'hampir_habis',
      isHabis: st == 'habis',
    );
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
                        onPressed: () => CriticalStockSheet.show(context, onChanged: _load),
                      ),
                      InkWell(
                        onTap: () => Navigator.push(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const ProfileOperatorScreen(), transitionsBuilder: (c, anim, a2, child) => SlideTransition(position: anim.drive(Tween(begin: const Offset(1.0, 0.0), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic))), child: child))),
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
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(color: const Color(0xFFE9ECFB), borderRadius: BorderRadius.circular(12)),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.circle, color: Color(0xFF16A34A), size: 6),
                                      SizedBox(width: 5),
                                      Text('Live Sync', style: TextStyle(color: Color(0xFF3B4658), fontSize: 9.5, fontWeight: FontWeight.w800)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text('Monitoring porsi makanan hangat & riwayat slot vending', style: TextStyle(color: Colors.black54, fontSize: 12)),
                            const SizedBox(height: 24),
                            GridView.count(
                              crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisSpacing: 14, mainAxisSpacing: 14, childAspectRatio: 1.52,
                              children: [
                                OpReveal(index: 0, child: _buildStatCard('Total Varian', '${_loading || _inv == null ? _i(_stats['total_variants']) : _menuCount}', ' Menu', Icons.restaurant, const Color(0xFFFFE9DA), const Color(0xFFD84315), Colors.white)),
                                OpReveal(index: 1, child: _buildStatCard('Total Stok', '${_i(_stats['total_stock'])}', ' / ${_i(_stats['max_stock'])} porsi', Icons.inventory_2_outlined, const Color(0xFFE3E8FC), const Color(0xFF1E293B), Colors.white)),
                                OpReveal(index: 2, child: _buildStatCard('Hampir Habis', '${_i(_stats['almost_empty'])}', ' Varian', Icons.warning_amber_rounded, const Color(0xFFFFDDCF), const Color(0xFFC2410C), const Color(0xFFFFEBE4), isAlert: true)),
                                OpReveal(index: 3, child: _buildStatCard('Habis Kosong', '${_i(_stats['out_of_stock'])}', ' Slot Kosong', Icons.shopping_cart_outlined, const Color(0xFFFFD6D6), const Color(0xFFC62828), const Color(0xFFFFE7E7), isAlert: true, isDanger: true)),
                              ],
                            ),
                            const SizedBox(height: 24),
                            OpReveal(
                              index: 4,
                              child: PressBounce(
                                child: ElevatedButton(
                                onPressed: () {
                                  Navigator.push(context, PageRouteBuilder(pageBuilder: (context, animation, secondaryAnimation) => const AddFoodScreen(), transitionsBuilder: (context, animation, secondaryAnimation, child) {
                                    return SlideTransition(position: animation.drive(Tween(begin: const Offset(1.0, 0.0), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic))), child: child);
                                  })).then((_) => _load());
                                },
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2C3545), shadowColor: const Color(0xFF2C3545), minimumSize: const Size(double.infinity, 56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 4),
                                child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.add_circle_outline, color: Colors.white, size: 20), SizedBox(width: 8), Text('+ Tambah Makanan Baru', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800))]),
                              ),
                              ),
                            ),
                            if (_drafts.isNotEmpty) _buildDraftsSection(),
                            const SizedBox(height: 32),
                            Row(
                              children: [
                                const Text('Katalog Menu', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                const SizedBox(width: 8),
                                Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFE3E8FC), borderRadius: BorderRadius.circular(12)), child: Text('$_menuCount Menu', style: const TextStyle(color: Color(0xFF1E293B), fontSize: 10, fontWeight: FontWeight.w800)))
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
                            ..._catalog.asMap().entries.map((e) => OpReveal(index: e.key, child: _itemFrom(e.value))),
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
          bottomNavigationBar: OperatorBottomNav(
            currentIndex: 1,
            onTap: (index) {
              if (index == 0) {
                Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const DashboardScreen(), transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero));
              } else if (index == 2) {
                Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const RevenueScreen(), transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero));
              }
            },
          ),
        ),
      ),
      );
    }

  // --- WIDGET HELPER ---
  Widget _buildStatCard(String title, String value, String unit, IconData icon, Color iconBg, Color iconColor, Color cardBg, {bool isAlert = false, bool isDanger = false}) {
    final accent = isAlert ? (isDanger ? const Color(0xFFB71C1C) : const Color(0xFFB3411B)) : const Color(0xFF1E1E2C);
    final labelColor = isAlert ? (isDanger ? const Color(0xFFC62828) : const Color(0xFFC2410C)) : const Color(0xFF3B3B4A);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.035), blurRadius: 12, offset: const Offset(0, 4))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: labelColor, fontWeight: FontWeight.w700)))),
              Container(width: 32, height: 32, decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 16, color: iconColor)),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(value, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: accent, height: 1.0)),
                Text(unit, style: TextStyle(fontSize: 11.5, color: isAlert ? accent : const Color(0xFF5D4E46), fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInventoryItem({required Map<String, dynamic> raw, required String title, required String price, required String slot, required int currentStock, required int maxStock, required String temp, required String status, required Color statusColor, required String desc, required String imgPath, bool isRestockCepat = false, bool isHabis = false, bool isInactive = false}) {
    final progress = isHabis ? 0.0 : (currentStock / maxStock).clamp(0.0, 1.0).toDouble();

    // warna badge status (sesuai desain: terbatas = peach, tersedia = mint, habis = merah muda)
    final Color badgeBg = isInactive ? const Color(0xFFE5E7EB) : isHabis ? const Color(0xFFFFD9D9) : (isRestockCepat ? const Color(0xFFFFDCCB) : const Color(0xFFC9F7DE));
    final Color badgeFg = isInactive ? const Color(0xFF4B5563) : isHabis ? const Color(0xFFB91C1C) : (isRestockCepat ? const Color(0xFFC2410C) : const Color(0xFF047857));
    final stockText = isRestockCepat ? '$currentStock / $maxStock porsi' : '$currentStock dari $maxStock porsi';
    final stockColor = isHabis ? const Color(0xFFD32F2F) : (isRestockCepat ? const Color(0xFFEA580C) : const Color(0xFF5D4E46));

    final image = AppImage(assetPath: imgPath, width: 78, height: 78, fit: BoxFit.cover, placeholderLabel: title);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.045), blurRadius: 16, offset: const Offset(0, 6))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: isHabis
                        ? ColorFiltered(
                            colorFilter: const ColorFilter.matrix(<double>[
                              0.2126, 0.7152, 0.0722, 0, 0,
                              0.2126, 0.7152, 0.0722, 0, 0,
                              0.2126, 0.7152, 0.0722, 0, 0,
                              0, 0, 0, 1, 0,
                            ]),
                            child: image,
                          )
                        : image,
                  ),
                  if (isHabis)
                    Container(
                      width: 78,
                      height: 78,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.38), borderRadius: BorderRadius.circular(14)),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFDC2626), width: 1.2)),
                          child: const Text('HABIS', style: TextStyle(color: Color(0xFFDC2626), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.4)),
                        ),
                      ),
                    ),
                  if (!isHabis)
                    Positioned(
                      bottom: 5,
                      left: 5,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xAA1B1B1B), borderRadius: BorderRadius.circular(6)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.local_fire_department, color: Color(0xFFFF8A3D), size: 10),
                          const SizedBox(width: 2),
                          Text(temp, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1E1E2C), height: 1.18))),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(12)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.circle, color: badgeFg, size: 6),
                            const SizedBox(width: 4),
                            Text(status, style: TextStyle(color: badgeFg, fontSize: 9, fontWeight: FontWeight.w800)),
                          ]),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(price, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: isRestockCepat ? const Color(0xFFC2410C) : const Color(0xFF8D3B00))),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                          decoration: BoxDecoration(color: isRestockCepat ? const Color(0xFFFFE3D3) : const Color(0xFFE6E9FB), borderRadius: BorderRadius.circular(6)),
                          child: Text(slot, style: TextStyle(color: isRestockCepat ? const Color(0xFF9A3412) : const Color(0xFF1E293B), fontSize: 9, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.circle, size: 4, color: Color(0xFF9CA3AF)),
                        const SizedBox(width: 8),
                        Flexible(child: Text(stockText, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: stockColor))),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // progress stok tumbuh dengan animasi
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: progress),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: v, backgroundColor: const Color(0xFFE6E9FB), valueColor: AlwaysStoppedAnimation(statusColor), minHeight: 7),
            ),
          ),
          const SizedBox(height: 12),
          Text(desc, style: const TextStyle(color: Color(0xFF5B5B66), fontSize: 11.5, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () {
                    // Navigasi ke EditFoodScreen
                    Navigator.push(context, PageRouteBuilder(pageBuilder: (context, animation, secondaryAnimation) => EditFoodScreen(product: raw), transitionsBuilder: (context, animation, secondaryAnimation, child) {
                      return SlideTransition(position: animation.drive(Tween(begin: const Offset(1.0, 0.0), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic))), child: child);
                    })).then((_) => _load());
                  },
                  icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF1E293B)),
                  label: const Text('Edit', style: TextStyle(color: Color(0xFF1E293B), fontSize: 12.5, fontWeight: FontWeight.w800)),
                  style: TextButton.styleFrom(backgroundColor: const Color(0xFFE9ECFF), padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PressBounce(
                  child: ElevatedButton.icon(
                  onPressed: () {
                    // Membuka Bottom Sheet Restok Cepat
                    OpPopup.show(context, builder: (c) => QuickRestockSheet(slots: [raw], kioskId: _kioskId, onRestocked: _load));
                  },
                  icon: Icon(isHabis ? Icons.inventory_2_outlined : (isRestockCepat ? Icons.bolt_rounded : Icons.dashboard_customize_outlined), size: 16, color: (isHabis || isRestockCepat) ? Colors.white : const Color(0xFF1E1E2C)),
                  label: Text(isHabis ? 'Isi Ulang' : (isRestockCepat ? 'Restok Cepat' : 'Restok'), style: TextStyle(color: (isHabis || isRestockCepat) ? Colors.white : const Color(0xFF1E1E2C), fontSize: 12.5, fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isHabis ? const Color(0xFF2C3545) : (isRestockCepat ? const Color(0xFFFF6A13) : const Color(0xFFFFD9C4)),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                ),
                ),
              ),
              const SizedBox(width: 10),
              Tooltip(
                message: 'Hapus menu',
                child: InkWell(
                  borderRadius: BorderRadius.circular(13),
                  onTap: () async {
                    final id = _i(raw['product_id']);
                    if (id <= 0) return;
                    final done = await DeleteMenuDialog.confirmAndDelete(context, productId: id, name: title);
                    if (done) _load();
                  },
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: const Color(0xFFFFE9E9), borderRadius: BorderRadius.circular(13)),
                    child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 20),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- DRAF MENU (tersimpan di server, belum aktif di kios) ---
  Future<void> _openDraft(MenuDraft d) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => AddFoodScreen(draft: d)));
    _load();
  }

  /// Jadikan draf sebagai menu utama. Bila datanya sudah lengkap, langsung diaktifkan;
  /// bila belum (nama/harga/slot), form dibuka agar operator melengkapinya.
  Future<void> _activateDraft(MenuDraft d) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!d.isComplete) {
      messenger.showSnackBar(const SnackBar(content: Text('Lengkapi nama, harga, dan slot dulu, lalu tekan "Simpan & Aktifkan".')));
      await _openDraft(d);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Jadikan menu utama?', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text('"${d.name}" akan ditambahkan ke kios (${_rp(d.price)}) dan drafnya dihapus. Stok diisi lewat Restok.', style: const TextStyle(fontSize: 13, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          PressBounce(
            child: ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6A13), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: const Text('Ya, Aktifkan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final res = await MenuDraftStore.publish(id: d.id);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(res.message), backgroundColor: res.ok ? Colors.green : Colors.red));
    _load();
  }

  Future<void> _deleteDraft(MenuDraft d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Hapus draf ini?', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text('Draf "${d.name}" akan dihapus permanen.', style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hapus', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w800))),
        ],
      ),
    );
    if (ok != true) return;
    final res = await MenuDraftStore.delete(d.id);
    if (!mounted) return;
    if (!res.ok) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message), backgroundColor: Colors.red));
    _load();
  }

  Widget _buildDraftsSection() {
    String when(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 28),
        Row(children: [
          const Text('Draf Menu', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFFFFE3D3), borderRadius: BorderRadius.circular(12)),
            child: Text('${_drafts.length}', style: const TextStyle(color: Color(0xFFC2410C), fontSize: 10, fontWeight: FontWeight.w800)),
          ),
        ]),
        const SizedBox(height: 4),
        const Text('Belum tampil ke pelanggan dan belum memakai slot kios. Ubah, lalu aktifkan untuk menjadikannya menu utama.', style: TextStyle(fontSize: 11, color: Colors.black54, height: 1.35)),
        const SizedBox(height: 12),
        ..._drafts.map((d) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFFFD0B5), width: 1.2)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: const Color(0xFFFFF0E3), borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Icons.edit_note_rounded, color: Color(0xFFD84315)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF1E1E2C))),
                            const SizedBox(height: 2),
                            Text('${d.price > 0 ? _rp(d.price) : 'Harga belum diisi'} • ${when(d.updatedAt)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: Colors.black54)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: d.isComplete ? const Color(0xFFC9F7DE) : const Color(0xFFFFE9B8), borderRadius: BorderRadius.circular(10)),
                        child: Text(d.isComplete ? 'Siap' : 'Belum lengkap', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: d.isComplete ? const Color(0xFF047857) : const Color(0xFF92400E))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => _openDraft(d),
                          icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF1E293B)),
                          label: const Text('Ubah', style: TextStyle(color: Color(0xFF1E293B), fontSize: 12, fontWeight: FontWeight.w800)),
                          style: TextButton.styleFrom(backgroundColor: const Color(0xFFE9ECFF), padding: const EdgeInsets.symmetric(vertical: 11), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextButton.icon(
                          onPressed: () => _activateDraft(d),
                          icon: const Icon(Icons.rocket_launch_outlined, size: 16, color: Colors.white),
                          label: const Text('Jadikan Menu Utama', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                          style: TextButton.styleFrom(backgroundColor: const Color(0xFFFF6A13), padding: const EdgeInsets.symmetric(vertical: 11), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _deleteDraft(d),
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(color: const Color(0xFFFFE9E9), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 19),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )),
      ],
    );
  }
}
