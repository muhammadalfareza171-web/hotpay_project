import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../widgets/app_image.dart';
import '../../../core/theme/app_colors.dart';

/// Restok cepat satu slot. Jumlah disimpan ke database lewat POST /api/operator/restock;
/// server menolak bila melebihi kapasitas slot dan mencatat riwayat stok.
class QuickRestockSheet extends StatefulWidget {
  /// Slot yang bisa dipilih (format sama dengan /operator/alerts atau /operator/inventory).
  final List<Map<String, dynamic>> slots;

  /// Dipanggil setelah restok berhasil agar layar induk memuat ulang datanya.
  final VoidCallback? onRestocked;

  const QuickRestockSheet({super.key, required this.slots, this.onRestocked});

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
  int get _room => (_capacity - _current).clamp(0, 100000);

  @override
  void initState() {
    super.initState();
    _resetAdded();
  }

  void _resetAdded() {
    _added = _room == 0 ? 0 : _room;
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
    final total = _current + _added;

    return Container(
      margin: const EdgeInsets.only(top: 60),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(12)),
                  child: const Text('AKSI OPERATOR KIOS', style: TextStyle(color: Color(0xFF8D3B00), fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                ),
                IconButton(
                  icon: Container(padding: const EdgeInsets.all(4), decoration: const BoxDecoration(color: AppColors.surfaceSecondary, shape: BoxShape.circle), child: const Icon(Icons.close, size: 16)),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('Restok Makanan', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
            const SizedBox(height: 4),
            const Text('Masukkan jumlah porsi yang baru diisi ke baki slot.', style: TextStyle(color: Colors.black54, fontSize: 12)),
            const SizedBox(height: 16),
            if (widget.slots.length > 1)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(widget.slots.length, (i) {
                  final s = widget.slots[i];
                  return ChoiceChip(
                    label: Text('${s['slot_code']} • ${s['product_name']}'),
                    selected: _selected == i,
                    onSelected: (_) => setState(() {
                      _selected = i;
                      _error = null;
                      _resetAdded();
                    }),
                  );
                }),
              ),
            if (widget.slots.length > 1) const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(20)),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AppImage(assetPath: _slot['image_url']?.toString() ?? '', width: 60, height: 60, placeholderLabel: _slot['product_name']?.toString()),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SLOT ${_slot['slot_code']}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black54)),
                        Text(_slot['product_name']?.toString() ?? '-', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        Text('Stok saat ini $_current / $_capacity porsi', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('Tambah porsi', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(onPressed: _added > 1 ? () => setState(() => _added--) : null, icon: const Icon(Icons.remove)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text('$_added', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
                ),
                IconButton.filledTonal(onPressed: _added < _room ? () => setState(() => _added++) : null, icon: const Icon(Icons.add)),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                _room == 0 ? 'Baki sudah penuh.' : 'Stok setelah restok: $total / $_capacity porsi',
                style: const TextStyle(color: Colors.black54, fontSize: 12),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF6B00),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                ),
                onPressed: (_saving || _added < 1) ? null : _save,
                child: _saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Simpan Restok', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
