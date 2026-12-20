import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/menu_draft_store.dart';
import '../../widgets/press_bounce.dart';

class AddFoodScreen extends StatefulWidget {
  /// Bila diisi, form dibuka dengan isi draf tersebut (lanjutkan draf).
  final MenuDraft? draft;

  const AddFoodScreen({super.key, this.draft});

  @override
  State<AddFoodScreen> createState() => _AddFoodScreenState();
}

class _AddFoodScreenState extends State<AddFoodScreen> {
  // State untuk form interaktif
  String _selectedCategory = 'Makanan Berat';
  int _targetTemp = 85; // Default Suhu Panas Maks
  bool _showInMenu = true;
  bool _autoAlert = true;
  int? _selectedSlotId;
  List<Map<String, dynamic>> _slots = [];
  bool _saving = false;
  Uint8List? _image;

  final _name = TextEditingController();
  final _desc = TextEditingController();
  final _prep = TextEditingController(text: '180');
  final _portion = TextEditingController();
  final _price = TextEditingController();
  final _capacity = TextEditingController();
  final _threshold = TextEditingController();

  /// id draf di server (null = menu baru biasa). Menyimpan ulang memperbarui draf yang sama.
  late final int? _draftId = widget.draft?.id;
  bool _draftHasImage = false;
  int? _draftSlotId;
  bool _savingDraft = false;

  @override
  void initState() {
    super.initState();
    _applyDraft();
    _baseline = _snap();
    _loadSlots();
  }

  /// Gambaran isi form, untuk mendeteksi perubahan yang belum disimpan.
  late String _baseline;
  String _snap() => [
        _name.text, _desc.text, _prep.text, _portion.text, _price.text, _capacity.text, _threshold.text,
        _selectedCategory, '$_targetTemp', '$_showInMenu', '${_image?.length ?? 0}',
      ].join('|');

  bool get _dirty => !_saving && !_savingDraft && _snap() != _baseline;

  /// Tombol Kembali / panah / Batalkan: bila ada isi yang belum disimpan, tawarkan pilihan dulu.
  Future<void> _onBack(bool didPop, Object? result) async {
    if (didPop) return;
    if (!_dirty) {
      Navigator.pop(context);
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Keluar tanpa menyimpan?', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('Isian menu ini belum disimpan. Simpan sebagai draf agar bisa dilanjutkan nanti, atau buang.', style: TextStyle(fontSize: 13, height: 1.4)),
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'stay'), child: const Text('Lanjut Mengisi')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: const Text('Buang', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w800))),
          PressBounce(
            child: ElevatedButton(
            onPressed: () => Navigator.pop(ctx, 'draft'),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6A13), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: const Text('Simpan Draf', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'discard') {
      Navigator.pop(context);
    } else if (choice == 'draft') {
      _saveDraft();
    }
  }

  /// Isi ulang form dari draf yang tersimpan di server.
  void _applyDraft() {
    final d = widget.draft;
    if (d == null) return;
    final r = d.raw;
    _name.text = r['product_name']?.toString() ?? '';
    _desc.text = r['description']?.toString() ?? '';
    if (r['prep_time_sec'] != null) _prep.text = '${r['prep_time_sec']}';
    _portion.text = r['portion_size']?.toString() ?? '';
    if (d.price > 0) _price.text = '${d.price}';
    if (r['capacity'] != null) _capacity.text = '${r['capacity']}';
    if (r['low_stock_threshold'] != null) _threshold.text = '${r['low_stock_threshold']}';
    _selectedCategory = r['category']?.toString() ?? _selectedCategory;
    if (r['target_temp'] is num) _targetTemp = (r['target_temp'] as num).toInt();
    if (r['is_active'] is bool) _showInMenu = r['is_active'] as bool;
    _draftHasImage = d.hasImage;
    _draftSlotId = d.slotId;
  }

  /// Isi form -> field yang dipakai server (sama untuk draf dan menu).
  Map<String, String> _formFields({bool forDraft = false}) {
    final fields = <String, String>{
      'product_name': _name.text.trim(),
      'category': _selectedCategory,
      'description': _desc.text.trim(),
      'target_temp': '$_targetTemp',
      'is_active': _showInMenu ? '1' : '0',
    };
    final price = int.tryParse(_price.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (price != null && price > 0) fields['price'] = '$price';
    if (_selectedSlotId != null) fields['slot_id'] = '$_selectedSlotId';
    final prep = int.tryParse(_prep.text.trim());
    if (prep != null) fields['prep_time_sec'] = '$prep';
    if (_portion.text.trim().isNotEmpty) fields['portion_size'] = _portion.text.trim();
    final cap = int.tryParse(_capacity.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (cap != null && cap > 0) fields['capacity'] = '$cap';
    final thr = int.tryParse(_threshold.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (thr != null) fields['low_stock_threshold'] = '$thr';
    return fields;
  }

  /// Simpan draf di SERVER: belum tampil ke pelanggan dan belum memakai slot kios.
  Future<void> _saveDraft() async {
    if (_savingDraft || _saving) return;
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Isi nama menu dulu sebelum menyimpan draf.')));
      return;
    }
    setState(() => _savingDraft = true);
    final res = await MenuDraftStore.save(id: _draftId, fields: _formFields(forDraft: true), image: _image);
    if (!mounted) return;
    setState(() => _savingDraft = false);
    if (!res.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message), backgroundColor: Colors.red));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, true);
    messenger.showSnackBar(const SnackBar(
      content: Text('Draf tersimpan. Buka bagian "Draf Menu" di halaman Stok untuk mengubah atau mengaktifkannya.'),
      backgroundColor: Color(0xFF2C3545),
    ));
  }

  @override
  void dispose() {
    for (final c in [_name, _desc, _prep, _portion, _price, _capacity, _threshold]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Slot nyata dari database (termasuk yang masih kosong).
  Future<void> _loadSlots() async {
    final slots = await ApiService.getOperatorSlots();
    if (!mounted) return;
    setState(() {
      _slots = slots;
      if (slots.isNotEmpty) {
        final empty = slots.where((s) => s['is_empty'] == true).toList();
        _selectedSlotId = ((empty.isNotEmpty ? empty.first : slots.first)['slot_id'] as num).toInt();
        if (_draftSlotId != null && slots.any((s) => (s['slot_id'] as num).toInt() == _draftSlotId)) {
          _selectedSlotId = _draftSlotId;
        }
      }
    });
  }

  Future<void> _pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1000, imageQuality: 85);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (mounted) setState(() => _image = bytes);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tidak bisa membuka galeri.')));
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    final name = _name.text.trim();
    final price = int.tryParse(_price.text.replaceAll(RegExp(r'[^0-9]'), ''));
    String? error;
    if (name.length < 3) {
      error = 'Nama menu minimal 3 karakter';
    } else if (price == null || price <= 0) {
      error = 'Harga jual belum valid';
    } else if (_selectedSlotId == null) {
      error = 'Pilih slot baki terlebih dahulu';
    }
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    setState(() => _saving = true);
    final fields = _formFields();
    fields['price'] = '$price';
    fields['slot_id'] = '$_selectedSlotId';

    // Dari draf: server membuat menu lalu menghapus drafnya. Menu baru: tambah biasa.
    final res = _draftId != null
        ? await MenuDraftStore.publish(id: _draftId, fields: fields, image: _image)
        : await ApiService.operatorAddProduct(fields: fields, image: _image);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!res.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message), backgroundColor: Colors.red));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, true);
    messenger.showSnackBar(const SnackBar(content: Text('Menu baru berhasil disimpan. Isi stoknya lewat Restok.'), backgroundColor: Colors.green));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onBack,
      child: GestureDetector(
      // ketuk area kosong -> keyboard tertutup
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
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
                        onPressed: () => Navigator.maybePop(context),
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
                            Text('TAMBAH MENU BARU', style: TextStyle(fontSize: 9, color: Colors.black54, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      const Icon(Icons.notifications_outlined, color: Color(0xFFD84315), size: 28),
                      const SizedBox(width: 12),
                      const CircleAvatar(backgroundColor: Color(0xFF8D3B00), radius: 16, child: Icon(Icons.person, color: Colors.white, size: 18)),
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
                      Row(
                        children: [
                          const Icon(Icons.important_devices, size: 14, color: Color(0xFF8D3B00)),
                          const SizedBox(width: 4),
                          const Expanded(child: Text('Modul Pemanas & Baki Kios', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF8D3B00)))),
                          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFFE0B2), borderRadius: BorderRadius.circular(8)), child: const Text('Mode Registrasi', style: TextStyle(color: Color(0xFFD84315), fontSize: 10, fontWeight: FontWeight.bold))),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text('Tambah Makanan Baru', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                      const SizedBox(height: 24),

                      // --- BAGIAN FOTO ---
                      _buildSectionCard(
                        title: 'Foto Hidangan Kios',
                        icon: Icons.add_a_photo_outlined,
                        badge: 'Wajib Diisi',
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)),
                          child: Column(
                            children: [
                              Container(padding: const EdgeInsets.all(16), decoration: const BoxDecoration(color: Color(0xFFE8EEFE), shape: BoxShape.circle), child: const Icon(Icons.image_outlined, size: 32, color: Color(0xFFD84315))),
                              const SizedBox(height: 16),
                              Text(_image != null ? 'Foto dipilih ✓' : (_draftHasImage ? 'Foto draf tersimpan ✓ (ketuk untuk ganti)' : 'Unggah Foto Makanan Kios'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                              const SizedBox(height: 4),
                              const Text('Format JPG/PNG rasio 1:1, min. 600x600 px.', style: TextStyle(fontSize: 11, color: Colors.black54)),
                              const SizedBox(height: 16),
                              PressBounce(
                                child: ElevatedButton.icon(
                                onPressed: _pickImage,
                                icon: const Icon(Icons.upload_file, size: 16, color: Color(0xFF8D3B00)),
                                label: const Text('Pilih dari Galeri / Kamera', style: TextStyle(color: Color(0xFF8D3B00), fontSize: 12, fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: Colors.grey.shade300))),
                              ),
                              )
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // --- BAGIAN 1: INFO DASAR ---
                      _buildSectionCard(
                        stepNum: '1',
                        title: 'Informasi Dasar Menu',
                        subtitle: 'Langkah 1 dari 4',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabelRow('Nama Menu Hidangan', true, 'Maks. 40 Karakter'),
                            _buildTextField('Contoh: Nasi Goreng Spesial Kios / Mie Ayam', controller: _name, maxLength: 40),
                            const SizedBox(height: 16),
                            _buildLabelRow('Kategori Mesin Penyajian', true, ''),
                            Row(
                              children: [
                                Expanded(child: _buildToggleBtn('Makanan Berat', Icons.bento_outlined, _selectedCategory == 'Makanan Berat')),
                                const SizedBox(width: 12),
                                Expanded(child: _buildToggleBtn('Camilan', Icons.bakery_dining_outlined, _selectedCategory == 'Camilan')),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _buildLabelRow('Deskripsi Singkat untuk Konsumen', false, '0/150'),
                            _buildTextField('Jelaskan cita rasa makanan, bahan utama, dan keistimewaan hidangan....', maxLines: 3, controller: _desc),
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
                        stepNum: '2',
                        title: 'Spesifikasi Penyajian Otomatis Mesin Kios',
                        subtitle: 'Langkah 2 dari 4',
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_buildLabelRow('Estimasi Waktu Saji', true, ''), _buildTextField('180', suffix: 'Detik', controller: _prep, number: true)])),
                                const SizedBox(width: 16),
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_buildLabelRow('Ukuran Porsi Standar', true, ''), _buildTextField('1 Mangkok (350g)', controller: _portion)])),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(12)),
                              child: const Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.verified, color: Colors.green, size: 20),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('Jaminan Higienis & Suhu Terjaga', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E1E2C))),
                                        Text('Menu dikemas kedap udara, dipanaskan otomatis tanpa sentuhan tangan manusia saat pemesanan.', style: TextStyle(fontSize: 11, color: Colors.black54)),
                                      ],
                                    ),
                                  )
                                ],
                              ),
                            )
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // --- BAGIAN 3: HARGA ---
                      _buildSectionCard(
                        stepNum: '3',
                        title: 'Harga & Margin Otomatis',
                        subtitle: 'Langkah 3 dari 4',
                        trailingIcon: Icons.payments,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabelRow('Harga Jual Kios', true, ''),
                            _buildTextField('18000', prefix: 'Rp   ', controller: _price, number: true),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // --- BAGIAN 4: ALOKASI SLOT ---
                      _buildSectionCard(
                        stepNum: '4',
                        title: 'Alokasi Slot & Modul Pemanas',
                        subtitle: 'Langkah 4 dari 4',
                        trailingIcon: Icons.dns_outlined,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabelRow('Slot Baki Internal Kiosk', true, ''),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              decoration: BoxDecoration(color: AppColors.surfaceSecondary, borderRadius: BorderRadius.circular(12)),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<int>(
                                  value: _selectedSlotId,
                                  isExpanded: true,
                                  hint: const Text('Memuat slot...'),
                                  icon: const Icon(Icons.keyboard_arrow_down, color: Colors.black54),
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                                  items: _slots.map((sl) {
                                    final empty = sl['is_empty'] == true;
                                    return DropdownMenuItem<int>(
                                      value: (sl['slot_id'] as num).toInt(),
                                      child: Text('Slot ${sl['slot_code']} • ${empty ? 'kosong' : sl['product_name']}', overflow: TextOverflow.ellipsis),
                                    );
                                  }).toList(),
                                  onChanged: (v) => setState(() => _selectedSlotId = v),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_buildLabelRow('Kapasitas Baki', false, ''), _buildTextField('Contoh: 12', controller: _capacity, number: true)])),
                                const SizedBox(width: 16),
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_buildLabelRow('Ambang Restok Kritis', false, ''), _buildTextField('Contoh: 3', controller: _threshold, number: true)])),
                              ],
                            ),
                            const SizedBox(height: 20),
                            
                            // ==========================================
                            // KONTROL SLIDER SUHU (TELAH DIPERBAIKI)
                            // ==========================================
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Row(children: [Icon(Icons.thermostat, color: Color(0xFFD84315), size: 18), SizedBox(width: 6), Text('Target Suhu\nPenyajian', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))]),
                                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFFF0E5), borderRadius: BorderRadius.circular(12)), child: Text('$_targetTemp°C (${_targetTemp == 55 ? 'Sedang' : _targetTemp == 68 ? 'Standar' : 'Panas Maks'})', style: const TextStyle(color: Color(0xFFD84315), fontSize: 11, fontWeight: FontWeight.bold))),
                              ],
                            ),
                            const SizedBox(height: 16),
                            
                            // Pembungkus utama untuk menyatukan baris warna dan teks agar keduanya bisa diklik
                            Row(
                              children: [
                                // Kolom 55°C
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => setState(() => _targetTemp = 55),
                                    child: Column(
                                      children: [
                                        AnimatedContainer(
                                          duration: const Duration(milliseconds: 200),
                                          curve: Curves.easeOutCubic,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: _targetTemp >= 55 ? const Color(0xFFFF6B00) : AppColors.surfaceSecondary, 
                                            borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), bottomLeft: Radius.circular(6))
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text('55°C (Sedang)', style: TextStyle(fontSize: 10, fontWeight: _targetTemp == 55 ? FontWeight.w900 : FontWeight.bold, color: _targetTemp == 55 ? const Color(0xFF1E1E2C) : Colors.black87), textAlign: TextAlign.center),
                                      ],
                                    ),
                                  ),
                                ),
                                // Kolom 68°C (Tanpa spasi di antara baris warnanya agar menyatu lurus)
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => setState(() => _targetTemp = 68),
                                    child: Column(
                                      children: [
                                        AnimatedContainer(
                                          duration: const Duration(milliseconds: 200),
                                          curve: Curves.easeOutCubic,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: _targetTemp >= 68 ? const Color(0xFFFF6B00) : AppColors.surfaceSecondary
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text('68°C (Standar)', style: TextStyle(fontSize: 10, fontWeight: _targetTemp == 68 ? FontWeight.w900 : FontWeight.bold, color: _targetTemp == 68 ? const Color(0xFF1E1E2C) : Colors.black87), textAlign: TextAlign.center),
                                      ],
                                    ),
                                  ),
                                ),
                                // Kolom 85°C
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => setState(() => _targetTemp = 85),
                                    child: Column(
                                      children: [
                                        AnimatedContainer(
                                          duration: const Duration(milliseconds: 200),
                                          curve: Curves.easeOutCubic,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: _targetTemp == 85 ? const Color(0xFFFF6B00) : AppColors.surfaceSecondary, 
                                            borderRadius: const BorderRadius.only(topRight: Radius.circular(6), bottomRight: Radius.circular(6))
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text('85°C (Panas Maks)', style: TextStyle(fontSize: 10, fontWeight: _targetTemp == 85 ? FontWeight.w900 : FontWeight.bold, color: _targetTemp == 85 ? const Color(0xFF1E1E2C) : Colors.black87), textAlign: TextAlign.center),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            )
                            // ==========================================
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // --- BAGIAN NOTIFIKASI & SWITCH ---
                      _buildSectionCard(
                        title: 'Ketersediaan & Notifikasi',
                        icon: Icons.visibility_outlined,
                        iconColor: const Color(0xFFD84315),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(right: 16.0), 
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('Tampilkan di Menu Konsumen', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1E1E2C))),
                                        SizedBox(height: 4),
                                        Text('Izinkan pelanggan memilih menu ini di layar sentuh kios', style: TextStyle(fontSize: 11, color: Colors.black54)),
                                      ],
                                    ),
                                  ),
                                ),
                                Switch(
                                  value: _showInMenu, 
                                  onChanged: (val) => setState(() => _showInMenu = val), 
                                  activeThumbColor: const Color(0xFFFF6B00),
                                  activeTrackColor: const Color(0xFFFF6B00).withValues(alpha: 0.3),
                                  inactiveThumbColor: Colors.grey.shade400,
                                  inactiveTrackColor: Colors.grey.shade200,
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(right: 16.0), 
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('Peringatan Stok Menipis Otomatis', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1E1E2C))),
                                        SizedBox(height: 4),
                                        Text('Kirim peringatan jika tersisa <3 porsi', style: TextStyle(fontSize: 11, color: Colors.black54)),
                                      ],
                                    ),
                                  ),
                                ),
                                Switch(
                                  value: _autoAlert, 
                                  onChanged: (val) => setState(() => _autoAlert = val), 
                                  activeThumbColor: const Color(0xFFFF6B00),
                                  activeTrackColor: const Color(0xFFFF6B00).withValues(alpha: 0.3),
                                  inactiveThumbColor: Colors.grey.shade400,
                                  inactiveTrackColor: Colors.grey.shade200,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),

                      // --- TOMBOL SUBMIT ---
                      Container(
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
                            onTap: _submit,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('Simpan & Aktifkan Menu di Kios', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward, color: Colors.white, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: OutlinedButton(
                          onPressed: _savingDraft ? null : _saveDraft,
                          style: OutlinedButton.styleFrom(side: BorderSide(color: Colors.orange.shade200), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
                          child: _savingDraft ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFFD84315))) : const Text('Simpan Sebagai Draf', style: TextStyle(color: Color(0xFFD84315), fontSize: 14, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Center(child: TextButton(onPressed: () => Navigator.maybePop(context), child: const Text('Batalkan Perubahan', style: TextStyle(color: Colors.black54, fontWeight: FontWeight.bold)))),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      )));
  }

  // --- WIDGET HELPER KHUSUS FORM ---
  
  Widget _buildSectionCard({String? stepNum, IconData? icon, Color? iconColor, String? title, String? subtitle, String? badge, IconData? trailingIcon, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 15, offset: const Offset(0, 5))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (stepNum != null) Container(width: 24, height: 24, alignment: Alignment.center, decoration: const BoxDecoration(color: Color(0xFF8D3B00), shape: BoxShape.circle), child: Text(stepNum, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))),
              if (icon != null) Icon(icon, color: iconColor ?? const Color(0xFF8D3B00), size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null) Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                  ],
                ),
              ),
              if (subtitle != null) Text(subtitle, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black54)),
              if (badge != null) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFFF0E5), borderRadius: BorderRadius.circular(8)), child: Text(badge, style: const TextStyle(color: Color(0xFFD84315), fontSize: 9, fontWeight: FontWeight.bold))),
              if (trailingIcon != null) Icon(trailingIcon, color: const Color(0xFF8D3B00), size: 20),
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
              Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1E1E2C))),
              if (isRequired) const Text(' *', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            ],
          ),
          if (suffix.isNotEmpty) Text(suffix, style: const TextStyle(fontSize: 10, color: Colors.black54)),
        ],
      ),
    );
  }

  Widget _buildTextField(String hint, {String? prefix, String? suffix, int maxLines = 1, TextEditingController? controller, bool number = false, int? maxLength}) {
    return TextField(
      controller: controller,
      keyboardType: number ? TextInputType.number : null,
      inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
      maxLength: maxLength,
      maxLines: maxLines,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.grey.shade400, fontWeight: FontWeight.normal),
        prefixText: prefix,
        prefixStyle: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 14),
        counterText: '',
        suffixText: suffix,
        suffixStyle: const TextStyle(color: Color(0xFFD84315), fontWeight: FontWeight.bold, fontSize: 12),
        filled: true,
        fillColor: AppColors.surfaceSecondary,
        contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFFF6B00), width: 1.5)),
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
          color: isSelected ? const Color(0xFFE8EEFE) : AppColors.surfaceSecondary,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? Colors.blue.shade200 : Colors.transparent),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: isSelected ? const Color(0xFFD84315) : Colors.black54),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isSelected ? const Color(0xFF1E1E2C) : Colors.black87)),
          ],
        ),
      ),
    );
  }
}