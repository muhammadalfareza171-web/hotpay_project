import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/utils/alert_snooze.dart';
import '../../../core/utils/food_images.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/operator_theme.dart';
import '../../../widgets/app_image.dart';
import 'notification_sheet.dart';
import 'quick_restock_sheet.dart';
import 'operator_chrome.dart';

/// Pop-up "Stok Kritis!" (peringatan inventaris kios).
/// Data dari GET /operator/notifications/critical: slot yang habis / menipis, belum dibaca dan
/// tidak sedang ditunda. Semua tombol aktif:
///  - kartu slot / "Restok Cepat" -> sheet restok (disimpan ke database)
///  - "Tunda 15 Menit"            -> POST /operator/notifications/snooze
///  - ikon X                       -> tutup
///  - "Lihat semua notifikasi"     -> daftar notifikasi lengkap
class CriticalStockSheet extends StatefulWidget {
  /// Dipanggil setelah ada perubahan (restok / tunda) agar layar induk memuat ulang datanya.
  final VoidCallback? onChanged;

  const CriticalStockSheet({super.key, this.onChanged});

  /// Buka pop-up. Bila tidak ada stok kritis, langsung tampilkan daftar notifikasi biasa.
  static Future<void> show(BuildContext context, {VoidCallback? onChanged}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OperatorTheme(child: CriticalStockSheet(onChanged: onChanged)),
    );
  }

  @override
  State<CriticalStockSheet> createState() => _CriticalStockSheetState();
}

class _CriticalStockSheetState extends State<CriticalStockSheet> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _snoozing = false;

  static const _red = Color(0xFFD32F2F);
  static const _orange = Color(0xFFFF6B00);
  static const _brown = Color(0xFF8D3B00);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final d = await ApiService.getOperatorCritical();
    if (!mounted) return;
    setState(() {
      _data = d;
      _loading = false;
    });
  }

  int _int(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

  List<Map<String, dynamic>> get _slots => (_data?['slots'] is List)
      ? (_data!['slots'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  Map<String, dynamic> get _machine =>
      _data?['machine'] is Map ? Map<String, dynamic>.from(_data!['machine'] as Map) : <String, dynamic>{};

  /// "#VM001" untuk label "AKSI OPERATOR KIOS • #VM001".
  String get _kioskId {
    final code = _machine['code']?.toString() ?? '';
    if (code.isEmpty) return '';
    return code.startsWith('#') ? code : '#$code';
  }

  String get _kiosLine {
    final parts = (_machine['location']?.toString() ?? '')
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .take(2)
        .toList();
    return 'Kios ${_kioskId.isEmpty ? '' : _kioskId}${parts.isEmpty ? '' : ' • ${parts.join(', ')}'}';
  }

  String _ago(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'baru saja';
    if (d.inMinutes < 60) return '${d.inMinutes} menit lalu';
    if (d.inHours < 24) return '${d.inHours} jam lalu';
    return '${d.inDays} hari lalu';
  }

  void _openRestock(List<Map<String, dynamic>> slots) {
    if (slots.isEmpty) return;
    final rootContext = Navigator.of(context).context;
    final onChanged = widget.onChanged;
    Navigator.pop(context);
    showModalBottomSheet(
      context: rootContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OperatorTheme(child: QuickRestockSheet(slots: slots, kioskId: _kioskId, onRestocked: onChanged)),
    );
  }

  Future<void> _snooze() async {
    if (_snoozing) return;
    setState(() => _snoozing = true);
    final res = await ApiService.snoozeOperatorNotifications(minutes: 15);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (!res.ok) {
      setState(() => _snoozing = false);
      messenger.showSnackBar(SnackBar(content: Text(res.message.isEmpty ? 'Gagal menunda peringatan.' : res.message)));
      return;
    }
    AlertSnooze.snooze(const Duration(minutes: 15)); // banner dashboard ikut tersembunyi
    widget.onChanged?.call();
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Peringatan ditunda 15 menit.')));
  }

  void _openAllNotifications() {
    final rootContext = Navigator.of(context).context;
    final onChanged = widget.onChanged;
    Navigator.pop(context);
    showModalBottomSheet(
      context: rootContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const OperatorTheme(child: NotificationSheet()),
    ).then((_) => onChanged?.call());
  }

  @override
  Widget build(BuildContext context) {
    final slots = _slots;
    final scrollable = slots.length > 3; // <= 3 slot tampil utuh, > 3 baru bisa di-scroll

    final content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(20)),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, color: _red, size: 8),
                      SizedBox(width: 6),
                      Text('PERINGATAN INVENTARIS KIOS', style: TextStyle(color: _red, fontSize: 10, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.pop(context),
                  customBorder: const CircleBorder(),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Color(0xFFE8EAFF), shape: BoxShape.circle),
                    child: const Icon(Icons.close, size: 16, color: Color(0xFF1E1E2C)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Center(child: CircularProgressIndicator()))
            else if (_data == null)
              _errorState()
            else if (slots.isEmpty)
              _emptyState()
            else ...[
              Row(
                children: [
                  const Text('Stok Kritis!', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFFFE0E0), borderRadius: BorderRadius.circular(8)),
                    child: Text('${slots.length} Slot Bermasalah', style: const TextStyle(color: _red, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(_kiosLine, style: const TextStyle(color: Colors.black54, fontSize: 12)),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.schedule, size: 14, color: Colors.black45),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Terdeteksi: ${_data!['detected_at_label'] ?? '-'} (${_ago(_data!['detected_at']?.toString())})',
                      style: const TextStyle(color: Colors.black45, fontSize: 11),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ...slots.map((s) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _slotCard(s))),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: () => _openRestock(slots),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _orange,
                    elevation: 4,
                    shadowColor: _orange.withValues(alpha: 0.4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Restok Cepat', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward, color: Colors.white, size: 20),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _snoozing ? null : _snooze,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE6E9FF),
                    foregroundColor: const Color(0xFF4A5090),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  ),
                  icon: _snoozing
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.alarm, size: 18),
                  label: const Text('Tunda 15 Menit', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ],
        );

    return OpCenteredSheet(
      child: Container(
        // Kartu tepat di tengah layar, melayang di antara app bar & bottom nav (seperti Figma).
        margin: const EdgeInsets.symmetric(horizontal: 14),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: scrollable ? SingleChildScrollView(child: content) : content,
      ),
    );
  }

  Widget _errorState() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text('Peringatan stok tidak dapat dimuat.', style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _load, child: const Text('Coba Lagi')),
            ],
          ),
        ),
      );

  Widget _emptyState() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: SizedBox(
          width: double.infinity,
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle, color: AppColors.success, size: 48),
            const SizedBox(height: 12),
            const Text('Stok Aman', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
            const SizedBox(height: 6),
            const Text('Tidak ada slot yang perlu perhatian saat ini.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 12)),
            const SizedBox(height: 8),
            TextButton(onPressed: _openAllNotifications, child: const Text('Lihat semua notifikasi')),
          ],
        ),
        ),
      );

  Widget _slotCard(Map<String, dynamic> s) {
    final habis = s['is_out_of_stock'] == true;
    final qty = _int(s['stock_qty']);
    final cap = _int(s['capacity']);
    final threshold = _int(s['low_stock_threshold']);
    final percent = _int(s['percent']);
    final temp = s['temperature'];
    final accent = habis ? _red : _orange;
    final bg = const Color(0xFFFFF3EC);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _openRestock([s]),
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                        borderRadius: BorderRadius.circular(12),
                        child: AppImage(assetPath: FoodImages.resolve(s['product_name']?.toString() ?? '', s['image_url']?.toString() ?? ''), width: 64, height: 64, fit: BoxFit.cover, placeholderLabel: s['product_name']?.toString()),
                      ),
                      if (habis)
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(color: const Color(0xFFF2C4C4).withValues(alpha: 0.88), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.do_not_disturb_alt_outlined, color: Color(0xFF8D3B3B), size: 28),
                        )
                      else if (temp != null)
                        Positioned(
                          left: 4,
                          top: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(color: _brown, borderRadius: BorderRadius.circular(6)),
                            child: Text('$temp°C', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                          ),
                        ),
                    ],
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
                              decoration: BoxDecoration(color: const Color(0xFF2C3E50), borderRadius: BorderRadius.circular(6)),
                              child: Text('SLOT ${s['slot_code'] ?? '-'}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(10)),
                              child: Text(
                                habis ? 'HABIS ($qty / $cap)' : 'SISA $qty PORSI',
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(s['product_name']?.toString() ?? '-', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                        if (!habis) ...[
                          const SizedBox(height: 2),
                          Text('Ambang alarm: ≤ $threshold Porsi', style: const TextStyle(color: _orange, fontSize: 11, fontWeight: FontWeight.w700)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (!habis) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Sisa Kapasitas Baki', style: TextStyle(fontSize: 11, color: Colors.black54)),
                          Text('$percent% ($qty/$cap)', style: const TextStyle(fontSize: 11, color: _orange, fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (percent / 100).clamp(0.0, 1.0).toDouble(),
                          minHeight: 7,
                          backgroundColor: const Color(0xFFFFE0B2),
                          valueColor: const AlwaysStoppedAnimation(_orange),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
