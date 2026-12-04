import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../widgets/app_image.dart';
import 'quick_restock_sheet.dart';
import '../../../core/theme/app_colors.dart';

/// Notifikasi operasional (KF10): stok menipis / habis yang TERSIMPAN di server, termasuk yang
/// tertunda selama operator belum masuk akun. Menyentuh notifikasi = ditandai sudah dibaca.
class NotificationSheet extends StatefulWidget {
  const NotificationSheet({super.key});

  @override
  State<NotificationSheet> createState() => _NotificationSheetState();
}

class _NotificationSheetState extends State<NotificationSheet> {
  List<Map<String, dynamic>>? _items;
  bool _loading = true;
  bool _markingAll = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final data = await ApiService.getOperatorNotifications();
    if (!mounted) return;
    setState(() {
      _items = data == null
          ? null
          : ((data['notifications'] as List?) ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
      _loading = false;
    });
  }

  int _int(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

  List<Map<String, dynamic>> get _unread => (_items ?? const <Map<String, dynamic>>[]).where((n) => n['is_read'] != true).toList();

  /// Tandai satu notifikasi dibaca (langsung di layar, server menyusul).
  Future<void> _markRead(Map<String, dynamic> n) async {
    if (n['is_read'] == true) return;
    setState(() {
      n['is_read'] = true;
      n['is_pending'] = false;
    });
    final res = await ApiService.markOperatorNotificationRead(_int(n['notification_id']));
    if (!res.ok && mounted) {
      setState(() {
        n['is_read'] = false;
        n['is_pending'] = true;
      });
    }
  }

  Future<void> _markAll() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    final res = await ApiService.markAllOperatorNotificationsRead();
    if (!mounted) return;
    setState(() {
      _markingAll = false;
      if (res.ok) {
        for (final n in _items ?? const <Map<String, dynamic>>[]) {
          n['is_read'] = true;
          n['is_pending'] = false;
        }
      }
    });
  }

  String _ago(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'baru saja';
    if (d.inMinutes < 60) return '${d.inMinutes} menit lalu';
    if (d.inHours < 24) return '${d.inHours} jam lalu';
    if (d.inDays < 7) return '${d.inDays} hari lalu';
    return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final items = _items ?? const <Map<String, dynamic>>[];
    final unread = _unread;
    final maxHeight = MediaQuery.of(context).size.height * 0.9;

    return Container(
      margin: const EdgeInsets.only(top: 60),
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(20)),
                  child: const Row(
                    children: [
                      Icon(Icons.circle, color: Colors.red, size: 8),
                      SizedBox(width: 6),
                      Text('NOTIFIKASI OPERASIONAL', style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                IconButton(
                  icon: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: AppColors.surfaceSecondary, shape: BoxShape.circle),
                    child: const Icon(Icons.close, size: 16, color: Colors.black87),
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _loading || _items == null
                        ? 'Notifikasi'
                        : (unread.isEmpty ? 'Tidak Ada yang Baru' : 'Stok Perlu Perhatian'),
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C)),
                  ),
                ),
                if (unread.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(8)),
                    child: Text('${unread.length} Belum Dibaca', style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (_loading)
              const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: CircularProgressIndicator()))
            else if (_items == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Column(
                    children: [
                      const Text('Notifikasi tidak dapat dimuat.', style: TextStyle(color: Colors.black54)),
                      const SizedBox(height: 8),
                      OutlinedButton(onPressed: _load, child: const Text('Coba Lagi')),
                    ],
                  ),
                ),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('Belum ada notifikasi. Semua stok di atas ambang batas.', style: TextStyle(color: Colors.black54))),
              )
            else
              ...items.map((n) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _buildItem(n))),
            const SizedBox(height: 12),
            if (unread.isNotEmpty) ...[
              Container(
                width: double.infinity,
                height: 54,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFF7A00), AppColors.primary]),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [BoxShadow(color: const Color(0xFFFF6B00).withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 6))],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(28),
                    onTap: () {
                      final rootContext = Navigator.of(context).context;
                      // Satu entri per slot (notifikasi lama & baru untuk slot yang sama tidak dobel).
                      final bySlot = <int, Map<String, dynamic>>{};
                      for (final n in unread) {
                        final id = _int(n['slot_id']);
                        if (id > 0) bySlot[id] = n;
                      }
                      Navigator.pop(context);
                      showModalBottomSheet(
                        context: rootContext,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => QuickRestockSheet(slots: bySlot.values.toList()),
                      );
                    },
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
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: _markingAll ? null : _markAll,
                  icon: _markingAll
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.done_all_rounded, size: 18),
                  label: const Text('Tandai Semua Sudah Dibaca', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildItem(Map<String, dynamic> n) {
    final isRead = n['is_read'] == true;
    final current = _int(n['stock_qty']);
    final max = _int(n['capacity']) == 0 ? 1 : _int(n['capacity']);
    final isHabis = n['is_out_of_stock'] == true;
    final progress = (current / max).clamp(0.0, 1.0).toDouble();
    final accent = isHabis ? const Color(0xFFD32F2F) : const Color(0xFFFF6B00);

    return Opacity(
      opacity: isRead ? 0.62 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _markRead(n),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isRead ? const Color(0xFFF7F7F9) : const Color(0xFFFFF9F5),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: (isRead ? Colors.grey : accent).withValues(alpha: 0.18)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: AppImage(assetPath: n['image_url']?.toString() ?? '', width: 56, height: 56, placeholderLabel: n['product_name']?.toString()),
                      ),
                      if (isHabis)
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.block, color: Colors.white),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: const Color(0xFF2C3E50), borderRadius: BorderRadius.circular(6)),
                              child: Text('SLOT ${n['slot_code'] ?? '-'}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(10)),
                              child: Text(isHabis ? 'HABIS' : 'MENIPIS', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                            const Spacer(),
                            if (!isRead)
                              const Text('BARU', style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.w900)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(n['title']?.toString() ?? '-', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF1E1E2C))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(n['message']?.toString() ?? '', style: const TextStyle(color: Colors.black87, fontSize: 12, height: 1.4)),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: const Color(0xFFFFE0B2),
                  valueColor: AlwaysStoppedAnimation(accent),
                  minHeight: 7,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Stok saat ini $current/$max', style: const TextStyle(color: Colors.black54, fontSize: 11)),
                  Text(_ago(n['created_at']?.toString()), style: const TextStyle(color: Colors.black45, fontSize: 11)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
