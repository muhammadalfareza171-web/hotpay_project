import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/operator_theme.dart';
import '../../../core/utils/alert_snooze.dart';
import '../../../core/utils/food_images.dart';
import '../../../widgets/app_image.dart';
import 'operator_chrome.dart';
import 'quick_restock_sheet.dart';

/// Notifikasi operasional (KF10): stok menipis / habis yang TERSIMPAN di server, termasuk yang
/// tertunda selama operator belum masuk akun. Menyentuh notifikasi = ditandai sudah dibaca.
class NotificationSheet extends StatefulWidget {
  /// Info kios untuk baris "Kios #VM001 • lokasi" (opsional).
  final String kioskId;
  final String kioskLocation;

  /// Suhu mesin (untuk kotak "Pemanas Aktif" di sheet restok), opsional.
  final num? temperature;

  const NotificationSheet({super.key, this.kioskId = '', this.kioskLocation = '', this.temperature});

  @override
  State<NotificationSheet> createState() => _NotificationSheetState();
}

class _NotificationSheetState extends State<NotificationSheet> {
  List<Map<String, dynamic>>? _items;
  bool _loading = true;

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
          : ((data['notifications'] as List?) ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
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

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'baru saja';
    if (d.inMinutes < 60) return '${d.inMinutes} menit lalu';
    if (d.inHours < 24) return '${d.inHours} jam lalu';
    return '${d.inDays} hari lalu';
  }

  /// "11:28 WIB (2 menit lalu)" dari notifikasi terbaru.
  String? _detectedText(List<Map<String, dynamic>> list) {
    DateTime? newest;
    for (final n in list) {
      final t = DateTime.tryParse(n['created_at']?.toString() ?? '');
      if (t != null && (newest == null || t.isAfter(newest))) newest = t;
    }
    if (newest == null) return null;
    final wib = newest.toUtc().add(const Duration(hours: 7));
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    return '$hh:$mm WIB (${_ago(newest)})';
  }

  void _openRestock(List<Map<String, dynamic>> unread) {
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
      builder: (_) => OperatorTheme(
        child: QuickRestockSheet(
          slots: bySlot.values.toList(),
          kioskId: widget.kioskId,
          temperature: widget.temperature,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items ?? const <Map<String, dynamic>>[];
    final unread = _unread;
    final mq = MediaQuery.of(context);
    final topMargin = mq.padding.top + 72; // app bar tetap terlihat di belakang sheet
    final slotCount = unread.map((n) => _int(n['slot_id'])).toSet().length;
    final anyHabis = unread.any((n) => n['is_out_of_stock'] == true);
    final detected = _detectedText(unread.isNotEmpty ? unread : items);

    return Container(
      margin: EdgeInsets.only(top: topMargin),
      constraints: BoxConstraints(maxHeight: mq.size.height - topMargin),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Kepala sheet (latar lavender)
          Container(
            width: double.infinity,
            color: const Color(0xFFF0F1FF),
            padding: const EdgeInsets.fromLTRB(20, 10, 16, 12),
            child: Column(
              children: [
                Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFD3DAF7), borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: const Color(0xFFFFD9DC), borderRadius: BorderRadius.circular(20)),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: Color(0xFFC62828), size: 8),
                          SizedBox(width: 6),
                          Text('PERINGATAN INVENTARIS KIOS',
                              style: TextStyle(color: Color(0xFFB71C1C), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(color: Color(0xFFDCE3FA), shape: BoxShape.circle),
                        child: const Icon(Icons.close_rounded, size: 18, color: OpColors.navy),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        _loading || _items == null ? 'Notifikasi' : (unread.isEmpty ? 'Tidak Ada yang Baru' : (anyHabis ? 'Stok Kritis!' : 'Stok Menipis!')),
                        style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                      if (unread.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: const Color(0xFFFFD9DC), borderRadius: BorderRadius.circular(10)),
                          child: Text('${slotCount == 0 ? unread.length : slotCount} Slot Bermasalah',
                              style: const TextStyle(color: Color(0xFFB71C1C), fontSize: 12, fontWeight: FontWeight.w800)),
                        ),
                    ],
                  ),
                  if (widget.kioskId.isNotEmpty || widget.kioskLocation.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      [if (widget.kioskId.isNotEmpty) 'Kios ${widget.kioskId}', if (widget.kioskLocation.isNotEmpty) widget.kioskLocation].join(' • '),
                      style: const TextStyle(fontSize: 13, color: OpColors.brownText),
                    ),
                  ],
                  if (detected != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.schedule_rounded, size: 15, color: OpColors.brownText),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text('Terdeteksi: $detected',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: OpColors.brownText)),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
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
                  if (unread.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      height: 56,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF97316),
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [BoxShadow(color: const Color(0xFFF97316).withValues(alpha: 0.32), blurRadius: 14, offset: const Offset(0, 6))],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(30),
                          onTap: () => _openRestock(unread),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('Restok Cepat', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
                              SizedBox(width: 8),
                              Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Material(
                      color: const Color(0xFFE3E7FF),
                      borderRadius: BorderRadius.circular(30),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(30),
                        onTap: () {
                          AlertSnooze.snooze();
                          final messenger = ScaffoldMessenger.of(context);
                          Navigator.pop(context);
                          messenger.showSnackBar(const SnackBar(content: Text('Peringatan di dashboard ditunda 15 menit.')));
                        },
                        child: const SizedBox(
                          height: 50,
                          width: double.infinity,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.alarm_rounded, size: 18, color: OpColors.brownText),
                              SizedBox(width: 8),
                              Text('Tunda 15 Menit', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: OpColors.brownText)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(Map<String, dynamic> n) {
    final isRead = n['is_read'] == true;
    final current = _int(n['stock_qty']);
    final max = _int(n['capacity']) == 0 ? 1 : _int(n['capacity']);
    final isHabis = n['is_out_of_stock'] == true;
    final progress = (current / max).clamp(0.0, 1.0).toDouble();
    final name = n['product_name']?.toString() ?? '-';
    final photo = FoodImages.resolve(name, n['image_url']?.toString() ?? '');
    final threshold = n['threshold'] ?? n['alert_threshold'] ?? n['low_stock_threshold'];
    final temp = n['temperature'];

    return Opacity(
      opacity: isRead ? 0.6 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => _markRead(n),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isHabis ? const Color(0xFFFFF3F0) : const Color(0xFFFFF6EF),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: AppImage(assetPath: photo, width: 62, height: 62, fit: BoxFit.cover, placeholderLabel: name),
                      ),
                      if (isHabis)
                        Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(color: const Color(0xFFE57373).withValues(alpha: 0.55), borderRadius: BorderRadius.circular(14)),
                          child: const Icon(Icons.block_rounded, color: Colors.white, size: 26),
                        ),
                      if (!isHabis && temp is num)
                        Positioned(
                          left: 0,
                          top: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: const BoxDecoration(
                              color: Color(0xFFF97316),
                              borderRadius: BorderRadius.only(topRight: Radius.circular(6), bottomRight: Radius.circular(6)),
                            ),
                            child: Text('${temp.round()}°C', style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800)),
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
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: const Color(0xFF273244), borderRadius: BorderRadius.circular(5)),
                              child: Text('SLOT ${n['slot_code'] ?? '-'}',
                                  style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: isHabis ? const Color(0xFFC62828) : const Color(0xFFF97316),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(isHabis ? 'HABIS ($current / $max)' : 'SISA $current PORSI',
                                  style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                        if (!isHabis && threshold != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text('Ambang alarm: ≤ ${_int(threshold)} Porsi',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFC2410C))),
                          ),
                        if (!isRead)
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Text('BARU', style: TextStyle(color: Color(0xFFC62828), fontSize: 9.5, fontWeight: FontWeight.w900)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (!isHabis) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Sisa Kapasitas Baki', style: TextStyle(fontSize: 11.5, color: OpColors.brownText)),
                          Text('${(progress * 100).round()}% ($current/$max)',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFC2410C))),
                        ],
                      ),
                      const SizedBox(height: 7),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: OpColors.lavenderDeep,
                          valueColor: const AlwaysStoppedAnimation(Color(0xFFF97316)),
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
