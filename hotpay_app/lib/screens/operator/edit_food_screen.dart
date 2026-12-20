import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/services/api_service.dart';
import '../../widgets/app_image.dart';
import '../../widgets/press_bounce.dart';
import 'dashboard_screen.dart';
import 'widgets/operator_chrome.dart';
import 'revenue_screen.dart';
import 'widgets/critical_stock_sheet.dart';
import 'widgets/delete_menu_dialog.dart';
import 'profile_operator_screen.dart';
import '../../core/theme/app_colors.dart';

class EditFoodScreen extends StatefulWidget {
  /// Satu baris dari /api/operator/inventory (produk + slot). Dibaca & disimpan ke database.
  final Map<String, dynamic> product;

  const EditFoodScreen({super.key, required this.product});

  @override
  State<EditFoodScreen> createState() => _EditFoodScreenState();
}

class _EditFoodScreenState extends State<EditFoodScreen> {
  late String _selectedCategory;
  late int _targetTemp;
  late bool _isActive;
  late int _capacity;
  late int _alertThreshold;
  late final TextEditingController _name;
  late final TextEditingController _desc;
  late final TextEditingController _price;
  Uint8List? _newImage;
  bool _saving = false;

  Map<String, dynamic> get _p => widget.product;
  int _i(dynamic v, int d) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? d;

  @override
  void initState() {
    super.initState();
    _selectedCategory = (_p['category']?.toString() == 'Camilan') ? 'Camilan' : 'Makanan Berat';
    _targetTemp = _i(_p['temperature'], 85);
    _isActive = _p['is_active'] != false;
    _capacity = _i(_p['capacity'], 12);
    _alertThreshold = _i(_p['low_stock_threshold'], 3);
    _name = TextEditingController(text: _p['product_name']?.toString() ?? '');
    _desc = TextEditingController(text: _p['description']?.toString() ?? '');
    _price = TextEditingController(text: _i(_p['price'], 0).toString());
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1000, imageQuality: 85);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (mounted) setState(() => _newImage = bytes);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tidak bisa membuka galeri.')));
    }
  }

  Future<void> _delete() async {
    final id = _i(_p['product_id'], 0);
    if (id <= 0) return;
    final done = await DeleteMenuDialog.confirmAndDelete(context, productId: id, name: _name.text.trim().isEmpty ? (_p['product_name']?.toString() ?? 'menu') : _name.text.trim());
    if (done && mounted) Navigator.pop(context, true);
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    final price = int.tryParse(_price.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (name.length < 3 || price == null || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nama (min. 3 huruf) dan harga wajib diisi dengan benar.')));
      return;
    }
    setState(() => _saving = true);
    final res = await ApiService.operatorUpdateProduct(
      productId: _i(_p['product_id'], 0),
      fields: {
        'product_name': name,
        'category': _selectedCategory,
        'description': _desc.text.trim(),
        'price': '$price',
        'slot_id': '${_i(_p['slot_id'], 0)}',
        'capacity': '$_capacity',
        'low_stock_threshold': '$_alertThreshold',
        'target_temp': '$_targetTemp',
        'is_active': _isActive ? '1' : '0',
      },
      image: _newImage,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!res.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message), backgroundColor: Colors.red));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, true);
    messenger.showSnackBar(const SnackBar(content: Text('Menu berhasil diperbarui!'), backgroundColor: Colors.green));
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
                        onPressed: () => Navigator.pop(context),
                      ),
                      Image.asset('assets/images/logo.jpeg', height: 32, errorBuilder: (c, e, s) => const Icon(Icons.local_fire_department, color: Colors.orange, size: 32)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text('HotPay', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                SizedBox(width: 4),
                                Icon(Icons.circle, color: Colors.green, size: 8),
                              ],
                            ),
                            Text('EDIT MENU MAKANAN', style: TextStyle(fontSize: 9, color: Colors.black54, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.notifications_outlined, color: Color(0xFFD84315), size: 28),
                        onPressed: () => CriticalStockSheet.show(context),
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
            // 2. Konten Form Scroll
            // ==========================================
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Judul
                      const Text('Edit Menu & Harga', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                      const SizedBox(height: 4),
                      const Text('Perbarui detail hidangan, harga jual, dan profil pemanasan kios', style: TextStyle(fontSize: 12, color: Colors.black54)),
                      const SizedBox(height: 24),

                      // --- HEADER PRODUK & TOGGLE AKTIF ---
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 15, offset: const Offset(0, 5))]),
                        child: Row(
                          children: [
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                GestureDetector(onTap: _pickImage, child: ClipRRect(borderRadius: BorderRadius.circular(16), child: _newImage != null ? Image.memory(_newImage!, width: 90, height: 90, fit: BoxFit.cover) : AppImage(assetPath: _p['image_url']?.toString() ?? '', width: 90, height: 90, fit: BoxFit.cover, placeholderLabel: _p['product_name']?.toString()))),
                                IgnorePointer(child: Container(width: 90, height: 90, decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(16)))),
                                const IgnorePointer(child: Column(
                                  children: [
                                    Icon(Icons.camera_alt_outlined, color: Colors.white, size: 24),
                                    SizedBox(height: 4),
                                    Text('GANTI', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                  ],
                                ))
                              ],
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFFE0B2), borderRadius: BorderRadius.circular(8)), child: const Row(children: [Icon(Icons.grid_view_rounded, size: 12, color: Color(0xFF8D3B00)), SizedBox(width: 4), Text('Slot A2', style: TextStyle(color: Color(0xFF8D3B00), fontSize: 10, fontWeight: FontWeight.bold))])),
                                      Row(children: [const Icon(Icons.sensors, size: 12, color: Colors.green), const SizedBox(width: 4), Text('${_i(_p['stock_qty'], 0)} Porsi Sisa', style: const TextStyle(color: Colors.green, fontSize: 10, fontWeight: FontWeight.bold))]),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(_name.text.isEmpty ? '-' : _name.text, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text('Aktif di Katalog Kios', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E1E2C))),
                                      SizedBox(
                                        height: 24,
                                        child: Switch(
                                          value: _isActive, 
                                          onChanged: (val) => setState(() => _isActive = val),
                                          activeThumbColor: Colors.white,
                                          activeTrackColor: const Color(0xFF00C853),
                                          inactiveThumbColor: Colors.grey.shade400,
                                          inactiveTrackColor: Colors.grey.shade200,
                                        ),
                                      ),
                                    ],
                                  )
                                ],
                              ),
                            )
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // --- BAGIAN 1: INFO DASAR ---
                      _buildSectionCard(
                        title: 'Bagian 1: Informasi Dasar Menu',
                        icon: Icons.fastfood_outlined,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabelRow('Nama Menu Hidangan (Tampil di Kios)', false, ''),
                            _buildTextField('Nama menu', controller: _name, onChanged: (_) => setState(() {})),
                            const SizedBox(height: 16),
                            _buildLabelRow('Kategori Mesin Penyajian', false, ''),
                            Row(
                              children: [
                                Expanded(child: _buildToggleBtn('Makanan Berat', Icons.bento_outlined, _selectedCategory == 'Makanan Berat')),
                                const SizedBox(width: 12),
                                Expanded(child: _buildToggleBtn('Camilan', Icons.bakery_dining_outlined, _selectedCategory == 'Camilan')),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _buildLabelRow('Deskripsi Singkat untuk Konsumen', false, ''),
                            _buildTextField('Deskripsi singkat', controller: _desc, maxLines: 3),
                            const SizedBox(height: 16),
                            _buildLabelRow('Label Spesial Kios', false, ''),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(color: const Color(0xFFFFF0E5), borderRadius: BorderRadius.circular(12)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(children: List.generate(5, (index) => const Icon(Icons.star, size: 12, color: Colors.orange))),
                                  const SizedBox(width: 6),
                                  const Text('4.9', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFD84315))),
                                ],
                              ),
                            )
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // --- BAGIAN 2: SPESIFIKASI PENYAJIAN ---
                      _buildSectionCard(
                        title: 'Bagian 2: Spesifikasi Penyajian Otomatis Mesin Kios',
                        icon: Icons.precision_manufacturing_outlined,
                        child: GridView.count(
                          crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 2.2,
                          children: [
                            _buildSpecBox(Icons.timer_outlined, 'Waktu Saji Otomatis', '< 3 Menit Otomatis', 'Proses cepat siap konsumsi'),
                            _buildSpecBox(Icons.soup_kitchen_outlined, 'Ukuran Porsi', '1 Mangkok (350g)', 'Porsi standar higienis'),
                            _buildSpecBox(Icons.sanitizer_outlined, 'Standar Kebersihan', 'Food Grade 100°C', 'Sterilisasi uap mesin'),
                            _buildSpecBox(Icons.local_fire_department_outlined, 'Garansi Panas', 'Saji Hangat 85°C', 'Suhu optimal saji instan'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // --- BAGIAN 3: HARGA JUAL ---
                      _buildSectionCard(
                        title: 'Bagian 3: Harga Jual',
                        icon: Icons.payments_outlined,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabelRow('Harga Jual Kios (Rp)', false, ''),
                            _buildTextField('18000', prefix: 'Rp   ', controller: _price, number: true),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // --- BAGIAN 4: ALOKASI SLOT ---
                      _buildSectionCard(
                        title: 'Bagian 4: Alokasi Slot Baki & Pemanas',
                        icon: Icons.dns_outlined,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabelRow('Slot Baki Internal Kiosk', false, ''),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                              decoration: BoxDecoration(color: AppColors.surfaceSecondary, borderRadius: BorderRadius.circular(12)),
                              child: Text('Slot ${_p['slot_code']} - ${_p['product_name']}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87)),
                            ),
                            const SizedBox(height: 16),
                            
                            // Kapasitas & Threshold (Dengan Plus Minus Interaktif)
                            Row(
                              children: [
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_buildLabelRow('Kapasitas Baki Maks', false, ''), _buildCounterBox(_capacity, (val) => setState(() => _capacity = val))])),
                                const SizedBox(width: 16),
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_buildLabelRow('Peringatan Restok', false, ''), _buildCounterBox(_alertThreshold, (val) => setState(() => _alertThreshold = val))])),
                              ],
                            ),
                            const SizedBox(height: 24),
                            
                            // Kontrol Slider Suhu
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Row(children: [Icon(Icons.thermostat, color: Color(0xFFD84315), size: 18), SizedBox(width: 6), Text('Target Suhu Penyajian', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))]),
                                Text('$_targetTemp°C Saji Panas', style: const TextStyle(color: Color(0xFFD84315), fontSize: 12, fontWeight: FontWeight.w900)),
                              ],
                            ),
                            const SizedBox(height: 16),
                            
                            Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => setState(() => _targetTemp = 55),
                                    child: Column(
                                      children: [
                                        AnimatedContainer(duration: const Duration(milliseconds: 200), curve: Curves.easeOutCubic, height: 12, decoration: BoxDecoration(color: _targetTemp >= 55 ? const Color(0xFFFF6B00) : AppColors.surfaceSecondary, borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), bottomLeft: Radius.circular(6)))),
                                        const SizedBox(height: 8),
                                      ],
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => setState(() => _targetTemp = 68),
                                    child: Column(
                                      children: [
                                        AnimatedContainer(duration: const Duration(milliseconds: 200), curve: Curves.easeOutCubic, height: 12, decoration: BoxDecoration(color: _targetTemp >= 68 ? const Color(0xFFFF6B00) : AppColors.surfaceSecondary)),
                                        const SizedBox(height: 8),
                                      ],
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => setState(() => _targetTemp = 85),
                                    child: Column(
                                      children: [
                                        AnimatedContainer(duration: const Duration(milliseconds: 200), curve: Curves.easeOutCubic, height: 12, decoration: BoxDecoration(color: _targetTemp == 85 ? const Color(0xFFFF6B00) : AppColors.surfaceSecondary, borderRadius: const BorderRadius.only(topRight: Radius.circular(6), bottomRight: Radius.circular(6)))),
                                        const SizedBox(height: 8),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('55°C (Sedang)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black87)),
                                Text('68°C (Standar)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black87)),
                                Text('85°C (Panas Maks)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black87)),
                              ],
                            ),
                            const SizedBox(height: 24),
                            
                            // Info Durasi
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(children: [Icon(Icons.timer_outlined, size: 14, color: Colors.black54), SizedBox(width: 6), Text('Durasi Pemanasan Dispenser:', style: TextStyle(fontSize: 11, color: Colors.black87))]),
                                Text('180 Detik (< 3 Menit)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E1E2C))),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(children: [Icon(Icons.soup_kitchen_outlined, size: 14, color: Colors.black54), SizedBox(width: 6), Text('Ukuran Porsi Standar:', style: TextStyle(fontSize: 11, color: Colors.black87))]),
                                Text('1 Mangkok (350g)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),

                      // --- TOMBOL SUBMIT ---
                      PressBounce(
                        enabled: !_saving,
                        child: Container(
                        width: double.infinity,
                        height: 56,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFFF7A00), AppColors.primary]),
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [BoxShadow(color: const Color(0xFFFF6B00).withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 6))],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(28),
                            onTap: _save,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
                                SizedBox(width: 8),
                                Text('Simpan & Perbarui Menu', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: OutlinedButton.icon(
                          onPressed: _saving ? null : _delete,
                          icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 20),
                          label: const Text('Hapus Menu', style: TextStyle(color: Color(0xFFDC2626), fontSize: 14, fontWeight: FontWeight.w800)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFFFB4B4)),
                            backgroundColor: const Color(0xFFFFF1F1),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ==========================================
          // 3. Bottom Navigation Bar Terintegrasi
          // ==========================================
          bottomNavigationBar: OperatorBottomNav(
            currentIndex: 1,
            onTap: (index) {
              if (index == 0) {
                Navigator.pushAndRemoveUntil(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const DashboardScreen(), transitionDuration: Duration.zero), (route) => false);
              } else if (index == 1) {
                Navigator.pop(context); // Kembali ke list stok
              } else if (index == 2) {
                Navigator.pushAndRemoveUntil(context, PageRouteBuilder(pageBuilder: (c, a1, a2) => const RevenueScreen(), transitionDuration: Duration.zero), (route) => false);
              }
            },
          ),
        ),
      );
    }

  // --- WIDGET HELPER ---
  
  Widget _buildSectionCard({required String title, required IconData icon, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 15, offset: const Offset(0, 5))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFF8D3B00), size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C)))),
            ],
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }

  Widget _buildLabelRow(String text, bool isRequired, String suffix) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, left: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1E1E2C))),
              if (isRequired) const Text(' *', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            ],
          ),
          if (suffix.isNotEmpty) Text(suffix, style: const TextStyle(fontSize: 10, color: Colors.black54)),
        ],
      ),
    );
  }

  Widget _buildTextField(String hint, {String? prefix, int maxLines = 1, TextEditingController? controller, bool number = false, ValueChanged<String>? onChanged}) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: number ? TextInputType.number : null,
      inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
      maxLines: maxLines,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.grey.shade400, fontWeight: FontWeight.normal),
        prefixText: prefix,
        prefixStyle: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 14),
        filled: true,
        fillColor: AppColors.surfaceSecondary,
        contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
    );
  }

  Widget _buildToggleBtn(String label, IconData icon, bool isSelected) {
    return InkWell(
      onTap: () => setState(() => _selectedCategory = label),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFF7A00) : AppColors.surfaceSecondary,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: isSelected ? Colors.white : Colors.black54),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : Colors.black87)),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecBox(IconData icon, String title, String value, String sub) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: const Color(0xFF8D3B00)),
              const SizedBox(width: 4),
              Text(title, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.black54)),
            ],
          ),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
          const SizedBox(height: 2),
          Text(sub, style: const TextStyle(fontSize: 9, color: Colors.black38)),
        ],
      ),
    );
  }

  Widget _buildCounterBox(int value, Function(int) onChanged) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          InkWell(
            onTap: () => value > 0 ? onChanged(value - 1) : null,
            child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4)]), child: const Icon(Icons.remove, size: 16, color: Colors.black54)),
          ),
          Text('$value', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          InkWell(
            onTap: () => onChanged(value + 1),
            child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFFFF6B00), borderRadius: BorderRadius.circular(8), boxShadow: [BoxShadow(color: const Color(0xFFFF6B00).withValues(alpha: 0.3), blurRadius: 4)]), child: const Icon(Icons.add, size: 16, color: Colors.white)),
          ),
        ],
      ),
    );
  }
}