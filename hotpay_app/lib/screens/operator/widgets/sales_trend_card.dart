import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import 'operator_chrome.dart';
import 'sales_bar_chart.dart';

/// Kartu "Tren Penjualan" yang dipakai bersama oleh Dashboard dan Pendapatan,
/// sehingga tampilan, efek, dan perilaku grafiknya PERSIS sama di kedua layar.
///
/// [trends] = field `trends` dari server (list/map: 0 harian, 1 mingguan, 2 bulanan).
class SalesTrendCard extends StatefulWidget {
  final dynamic trends;
  final bool loading;

  const SalesTrendCard({super.key, required this.trends, this.loading = false});

  @override
  State<SalesTrendCard> createState() => _SalesTrendCardState();
}

class _SalesTrendCardState extends State<SalesTrendCard> {
  int _selected = 0; // 0 = Hari, 1 = Minggu, 2 = Bulan

  static const _months = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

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

  /// 2400000 -> "2.4jt", 3150000 -> "3.15jt", 85000 -> "85k".
  String _short(num v) {
    if (v >= 1000000) {
      var s = (v / 1000000).toStringAsFixed(2);
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
      return '${s}jt';
    }
    if (v >= 1000) return '${(v / 1000).round()}k';
    return '${v.round()}';
  }

  Map<String, dynamic>? _pick(int i) {
    final raw = widget.trends;
    if (raw is List && raw.length > i && raw[i] is Map) return Map<String, dynamic>.from(raw[i] as Map);
    if (raw is Map && raw['$i'] is Map) return Map<String, dynamic>.from(raw['$i'] as Map);
    return null;
  }

  Map<String, dynamic> _build(int i) {
    final t = _pick(i);
    if (t == null) {
      return {
        'title': widget.loading ? 'Memuat...' : 'Data belum tersedia',
        'avg': '-',
        'target': null,
        'labels': <String>['-'],
        'texts': <String>[''],
        'raw': <double>[0.0],
        'full': <String>['Rp0'],
        'avgNum': null,
        'targetNum': null,
        'peak': '-',
        'peakIndex': -1,
        'currentIndex': 0,
        'current': 'Rp0',
      };
    }
    final labels = List<String>.from((t['labels'] as List).map((e) => e.toString()));
    final vals = (t['values'] as List).map((e) => (e as num).toDouble()).toList();
    final maxV = vals.isEmpty ? 0.0 : vals.reduce((a, b) => a > b ? a : b);
    final peak = t['peak'];
    final target = t['target'];
    final last = labels.isEmpty ? 0 : labels.length - 1;
    return {
      'title': i == 0 ? 'Harian (Bulan ${_months[DateTime.now().month - 1]})' : (t['title']?.toString() ?? ''),
      'avg': '${_rp((t['average'] as num?) ?? 0)}${t['unit'] ?? ''}',
      'target': (target is num && target > 0) ? _rp(target) : null,
      'labels': labels,
      'texts': vals.map((v) => _short(v)).toList(),
      'raw': vals,
      'full': vals.map((v) => _rp(v)).toList(),
      'avgNum': (t['average'] as num?)?.toDouble(),
      'targetNum': (target is num && target > 0) ? target.toDouble() : null,
      'peak': peak is Map ? '${peak['label']} (Rp${_short((peak['value'] as num?) ?? 0)})' : '-',
      'peakIndex': (maxV > 0) ? vals.indexOf(maxV) : -1,
      'currentIndex': (t['current_index'] is num) ? (t['current_index'] as num).toInt().clamp(0, last).toInt() : last,
      'current': 'Rp${_short((t['current'] as num?) ?? 0)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final d = _build(_selected);
    final labels = d['labels'] as List<String>;
    final raw = d['raw'] as List<double>;
    final target = d['target'] as String?;
    final unitName = const ['Hari', 'Mgg', 'Bln'][_selected];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Tren Penjualan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(d['title'] as String, key: ValueKey(d['title']), style: const TextStyle(fontSize: 11, color: OpColors.brownText)),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: OpColors.lavenderDeep, borderRadius: BorderRadius.circular(20)),
                child: Row(children: [_tab('Hari', 0), _tab('Minggu', 1), _tab('Bulan', 2)]),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: OpColors.lavender, borderRadius: BorderRadius.circular(12)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    _dash(const Color(0xFFFF6A13)),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text.rich(
                        TextSpan(style: const TextStyle(fontSize: 10, color: OpColors.brownText), children: [
                          const TextSpan(text: 'Rata-rata: '),
                          TextSpan(text: d['avg'] as String, style: const TextStyle(fontWeight: FontWeight.w800, color: OpColors.navy)),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ]),
                ),
                if (target != null) ...[
                  const SizedBox(width: 8),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    _dash(OpColors.navy),
                    const SizedBox(width: 5),
                    Text.rich(TextSpan(style: const TextStyle(fontSize: 10, color: OpColors.brownText), children: [
                      const TextSpan(text: 'Target: '),
                      TextSpan(text: target, style: const TextStyle(fontWeight: FontWeight.w800, color: OpColors.navy)),
                    ])),
                  ]),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(position: Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero).animate(anim), child: child),
            ),
            child: SalesBarChart(
              key: ValueKey('trend-$_selected-${labels.length}-${raw.fold<double>(0, (a, b) => a + b)}'),
              labels: labels,
              values: raw,
              shortTexts: d['texts'] as List<String>,
              fullTexts: d['full'] as List<String>,
              peakIndex: d['peakIndex'] as int,
              currentIndex: d['currentIndex'] as int,
              average: d['avgNum'] as double?,
              target: d['targetNum'] as double?,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: OpColors.lavender, borderRadius: BorderRadius.circular(12)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.circle, size: 9, color: Color(0xFF131B2E)),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text('Puncak: ${d['peak']}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: OpColors.navy)),
                    ),
                  ]),
                ),
                const SizedBox(width: 8),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.circle, size: 9, color: Color(0xFFFF6A13)),
                  const SizedBox(width: 5),
                  Text.rich(TextSpan(style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: OpColors.navy), children: [
                    TextSpan(text: '$unitName ini: '),
                    TextSpan(text: d['current'] as String, style: const TextStyle(color: Color(0xFFC2410C), fontWeight: FontWeight.w800)),
                  ])),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Penanda garis putus-putus kecil (legend rata-rata / target).
  Widget _dash(Color c) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          3,
          (i) => Container(
            width: 4,
            height: 2,
            margin: EdgeInsets.only(right: i == 2 ? 0 : 1.5),
            decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(1)),
          ),
        ),
      );

  Widget _tab(String title, int index) {
    final selected = _selected == index;
    return GestureDetector(
      onTap: () => setState(() => _selected = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(color: selected ? OpColors.navy : Colors.transparent, borderRadius: BorderRadius.circular(20)),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 220),
          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: selected ? Colors.white : OpColors.brownText),
          child: Text(title),
        ),
      ),
    );
  }
}
