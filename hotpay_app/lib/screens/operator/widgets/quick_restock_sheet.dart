import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/food_images.dart';
import '../../../widgets/app_image.dart';
import 'operator_chrome.dart';

/// Restok cepat satu slot. Jumlah disimpan ke database lewat POST /api/operator/restock;
/// server menolak bila melebihi kapasitas slot dan mencatat riwayat stok.
class QuickRestockSheet extends StatefulWidget {
  /// Slot yang bisa dipilih (format sama dengan /operator/alerts atau /operator/inventory).
  final List<Map<String, dynamic>> slots;

  /// Dipanggil setelah restok berhasil agar layar induk memuat ulang datanya.
  final VoidCallback? onRestocked;

  /// Nomor kios untuk label "AKSI OPERATOR KIOS • #VM001" (opsional).
  final String kioskId;

  /// Suhu pemanas untuk kotak "Pemanas Aktif" (opsional; disembunyikan bila kosong).
  final num? temperature;

  const QuickRestockSheet({super.key, required this.slots, this.onRestocked, this.kioskId = '', this.temperature});

  @override
  State<QuickRestockSheet> createState() => _QuickRestockSheetState();
}

class _QuickRestockSheetState extends State<QuickRestockSheet> {
  int _selected = 0;
  int _added = 1;
  bool _saving = false;
  String? _error;

  Map<String, dynamic> get _slot => widget.slots[_selected];
  int _int(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;
  int get _current => _int(_slot['stock_qty']);
  int get _capacity => _int(_slot['capacity'] ?? _slot['max_capacity']);
  /// Suhu pemanas: milik slot terpilih bila ada, kalau tidak suhu kios.
  num? get _temp => _slot['temperature'] is num ? _slot['temperature'] as num : widget.temperature;
  int get _room => (_capacity - _current).clamp(0, 100000);

  @override
  void initState() {
    super.initState();
    _resetAdded();
  }

  void _resetAdded() {
    _added = _room == 0 ? 0 : _room; // default: isi penuh
  }

  Future<void> _save() async {
    if (_saving || _added < 1) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await ApiService.operatorRestock(slotId: _int(_slot['slot_id']), addedQty: _added);
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _saving = false;
        _error = res.message;
      });
      return;
    }
    widget.onRestocked?.call();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text('Slot ${_slot['slot_code']} berhasil direstok (+$_added porsi).')));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slots.isEmpty) return const SizedBox.shrink();
    final name = _slot['product_name']?.toString() ?? '-';
    final photo = FoodImages.resolve(name, _slot['image_url']?.toString() ?? '');
    final habis = _current == 0;
    final temp = _temp;
    final total = (_current + _added).clamp(0, _capacity == 0 ? 100000 : _capacity);

    return OpCenteredSheet(
      child: Container(
      // Sheet tepat di tengah layar, melayang di antara app bar & bottom nav (seperti Figma).
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(28))),
      // Tanpa scroll: seluruh isi selalu tampak. Di layar pendek isi mengecil otomatis (scaleDown).
      child: LayoutBuilder(
        builder: (context, box) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: SizedBox(
        width: box.maxWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFF0DCD2), borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0xFFFFEBDD), borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.circle, size: 8, color: OpColors.brown),
                      const SizedBox(width: 6),
                      Text('AKSI OPERATOR KIOS${widget.kioskId.isEmpty ? '' : ' • ${widget.kioskId}'}',
                          style: const TextStyle(color: OpColors.brown, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(color: Color(0xFFF0F1FF), shape: BoxShape.circle),
                    child: const Icon(Icons.close_rounded, size: 18, color: OpColors.navy),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('Aksi Cepat Slot & Restok Makanan',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.textPrimary, height: 1.2)),
            const SizedBox(height: 4),
            const Text('Pilih tindakan cepat untuk pengisian porsi atau perubahan konfigurasi slot baki.',
                style: TextStyle(color: OpColors.brownText, fontSize: 12.5, height: 1.35)),
            const SizedBox(height: 14),
            if (widget.slots.length > 1) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(widget.slots.length, (i) {
                  final s = widget.slots[i];
                  final sel = _selected == i;
                  return GestureDetector(
                    onTap: () => setState(() {
                      _selected = i;
                      _error = null;
                      _resetAdded();
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(color: sel ? OpColors.brown : OpColors.lavender, borderRadius: BorderRadius.circular(16)),
                      child: Text('${s['slot_code']} • ${s['product_name']}',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: sel ? Colors.white : OpColors.navy)),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 12),
            ],
            // Kartu slot
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: OpColors.lavender, borderRadius: BorderRadius.circular(18)),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AppImage(assetPath: photo, width: 56, height: 56, fit: BoxFit.cover, placeholderLabel: name),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(color: OpColors.brown, borderRadius: BorderRadius.circular(5)),
                              child: Text('SLOT ${_slot['slot_code']}',
                                  style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: const Color(0xFFFFD9DC), borderRadius: BorderRadius.circular(10)),
                              child: Text(habis ? 'Habis' : 'Menipis',
                                  style: const TextStyle(color: Color(0xFFB71C1C), fontSize: 9.5, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                        Text.rich(TextSpan(style: const TextStyle(fontSize: 12, color: OpColors.brownText), children: [
                          const TextSpan(text: 'Tersisa '),
                          TextSpan(text: '$_current', style: const TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.w700)),
                          TextSpan(text: ' dari $_capacity Porsi'),
                        ])),
                      ],
                    ),
                  ),
                  if (temp != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.local_fire_department_outlined, size: 14, color: Color(0xFFC2410C)),
                              const SizedBox(width: 3),
                              Text('${temp.round()}°C',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFFC2410C))),
                            ],
                          ),
                          const Text('Pemanas Aktif', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: OpColors.brownText)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Jumlah tambah porsi
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Jumlah Tambah Porsi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0xFFC9F2E2), borderRadius: BorderRadius.circular(8)),
                  child: Text('Slot Max $_capacity', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: OpColors.mintText)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: OpColors.lavender, borderRadius: BorderRadius.circular(18)),
              child: Row(
                children: [
                  _squareButton(Icons.remove_rounded, filled: false, enabled: _added > 1, onTap: () => setState(() => _added--)),
                  Expanded(
                    child: Column(
                      children: [
                        Text('$_added', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: OpColors.brown, height: 1.1)),
                        const Text('Porsi Tambahan', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: OpColors.brownText)),
                      ],
                    ),
                  ),
                  _squareButton(Icons.add_rounded, filled: true, enabled: _added < _room, onTap: () => setState(() => _added++)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _quickChip('+2 Porsi', 2),
                const SizedBox(width: 8),
                _quickChip('+4 Porsi', 4),
                const SizedBox(width: 8),
                _quickChip('+$_room (Isi Penuh 100%)', _room),
              ],
            ),
            const SizedBox(height: 10),
            // Kapasitas setelah restok
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(color: const Color(0xFFF7F8FE), borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: Text('Kapasitas Slot Setelah Restok', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: OpColors.brownText)),
                      ),
                      const SizedBox(width: 8),
                      Text('$total / $_capacity Porsi', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 10,
                      child: Row(
                        children: [
                          if (_current > 0) Expanded(flex: _current, child: Container(color: const Color(0xFFC7A692))),
                          if (_added > 0) Expanded(flex: _added, child: Container(color: const Color(0xFFF97316))),
                          if (_capacity - total > 0) Expanded(flex: _capacity - total, child: Container(color: OpColors.lavenderDeep)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('$_current Porsi Eksisting', style: const TextStyle(fontSize: 10.5, color: OpColors.brownText)),
                      Text('+$_added Porsi Baru', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFC2410C))),
                    ],
                  ),
                ],
              ),
            ),
            if (_room == 0) ...[
              const SizedBox(height: 8),
              const Text('Baki sudah penuh.', style: TextStyle(color: OpColors.brownText, fontSize: 12)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 12),
            Opacity(
              opacity: (_saving || _added < 1) ? 0.55 : 1,
              child: Container(
                width: double.infinity,
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFF97316), Color(0xFF9A3412)]),
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [BoxShadow(color: const Color(0xFFF97316).withValues(alpha: 0.28), blurRadius: 14, offset: const Offset(0, 6))],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(30),
                    onTap: (_saving || _added < 1) ? null : _save,
                    child: Center(
                      child: _saving
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                          : const Text('Konfirmasi Restok', style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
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

  Widget _squareButton(IconData icon, {required bool filled, required bool enabled, required VoidCallback onTap}) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: filled ? OpColors.orange : Colors.white, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: filled ? Colors.white : OpColors.brownText, size: 22),
        ),
      ),
    );
  }

  Widget _quickChip(String label, int value) {
    final enabled = value >= 1 && value <= _room;
    final selected = enabled && _added == value;
    return Expanded(
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: InkWell(
          onTap: enabled ? () => setState(() => _added = value) : null,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 46,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(color: selected ? const Color(0xFFFFDDCC) : OpColors.lavender, borderRadius: BorderRadius.circular(12)),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: selected ? const Color(0xFF3B1D0A) : OpColors.navy, height: 1.25)),
          ),
        ),
      ),
    );
  }
}
