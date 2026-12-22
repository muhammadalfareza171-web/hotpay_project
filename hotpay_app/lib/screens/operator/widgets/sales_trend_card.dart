import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../widgets/press_bounce.dart';
import 'operator_chrome.dart';
import 'sales_bar_chart.dart';

/// Kartu "Tren Penjualan" yang dipakai bersama oleh Dashboard dan Pendapatan,
/// sehingga tampilan, efek, dan perilaku grafiknya PERSIS sama di kedua layar.
///
/// [trends] = field `trends` dari server (list/map: 0 harian, 1 mingguan, 2 bulanan).
class SalesTrendCard extends StatefulWidget {
  final dynamic trends;
  final bool loading;

  /// Dipanggil setelah operator menyimpan target baru, agar layar induk memuat ulang data grafik.
  final VoidCallback? onTargetsChanged;

  const SalesTrendCard({super.key, required this.trends, this.loading = false, this.onTargetsChanged});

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
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeOutCubic,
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
                const SizedBox(width: 8),
                InkWell(
                  onTap: _editTargets,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _dash(OpColors.navy),
                      const SizedBox(width: 5),
                      if (target != null)
                        Text.rich(TextSpan(style: const TextStyle(fontSize: 10, color: OpColors.brownText), children: [
                          const TextSpan(text: 'Target: '),
                          TextSpan(text: target, style: const TextStyle(fontWeight: FontWeight.w800, color: OpColors.navy)),
                        ]))
                      else
                        const Text('Atur target', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFC2410C))),
                      const SizedBox(width: 4),
                      const Icon(Icons.edit_outlined, size: 12, color: Color(0xFF475569)),
                    ]),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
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

  Future<void> _editTargets() async {
    final saved = await OpPopup.show<bool>(context, builder: (_) => const _TargetEditor());
    if (saved == true) widget.onTargetsChanged?.call();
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
          curve: Curves.easeOutCubic,
          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: selected ? Colors.white : OpColors.brownText),
          child: Text(title),
        ),
      ),
    );
  }
}

/// Pop-up untuk mengatur target pendapatan harian / mingguan / bulanan (disimpan di server).
class _TargetEditor extends StatefulWidget {
  const _TargetEditor();

  @override
  State<_TargetEditor> createState() => _TargetEditorState();
}

class _TargetEditorState extends State<_TargetEditor> {
  final _daily = TextEditingController();
  final _weekly = TextEditingController();
  final _monthly = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _daily.dispose();
    _weekly.dispose();
    _monthly.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final t = await ApiService.getOperatorTargets();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (t == null) {
        _error = 'Target saat ini tidak dapat dimuat. Anda tetap bisa mengisi angka baru.';
      } else {
        _daily.text = '${t['daily']}';
        _weekly.text = '${t['weekly']}';
        _monthly.text = '${t['monthly']}';
      }
    });
  }

  int _n(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await ApiService.updateOperatorTargets(daily: _n(_daily), weekly: _n(_weekly), monthly: _n(_monthly));
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _saving = false;
        _error = res.message;
      });
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, true);
    messenger.showSnackBar(const SnackBar(content: Text('Target pendapatan disimpan.'), backgroundColor: Color(0xFF2C3545)));
  }

  Widget _field(String label, String hint, TextEditingController c, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF8D3B00))),
          const SizedBox(height: 6),
          TextField(
            controller: c,
            enabled: !_loading && !_saving,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              prefixIcon: Icon(icon, size: 18, color: const Color(0xFF8D3B00)),
              prefixText: 'Rp ',
              hintText: hint,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return OpDialogFrame(
      title: 'Atur Target Penjualan',
      subtitle: 'Garis target di grafik mengikuti angka ini',
      footer: SizedBox(
        height: 50,
        child: PressBounce(
          enabled: !(_loading || _saving),
          child: ElevatedButton(
          onPressed: (_loading || _saving) ? null : _save,
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF6A13), disabledBackgroundColor: const Color(0xFFFFB38A), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          child: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
              : const Text('Simpan Target', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
        ),
        ),
      ),
      child: _loading
          ? const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _field('Target per Hari', 'mis. 300000', _daily, Icons.today_outlined),
                _field('Target per Minggu', 'mis. 2000000', _weekly, Icons.date_range_outlined),
                _field('Target per Bulan', 'mis. 8000000', _monthly, Icons.calendar_month_outlined),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF1F2FD), borderRadius: BorderRadius.circular(12)),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 15, color: Color(0xFF475069)),
                      SizedBox(width: 8),
                      Expanded(child: Text('Isi 0 untuk menyembunyikan garis target pada tab tersebut.', style: TextStyle(fontSize: 11, color: Color(0xFF475069), height: 1.35))),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ],
            ),
    );
  }
}
