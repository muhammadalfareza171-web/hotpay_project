import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'operator_chrome.dart';

/// Chart batang penjualan operator (digambar langsung di kanvas supaya animasi mulus 60fps).
///  - batang tumbuh berurutan dengan efek memantul halus
///  - ketuk batang atau geser jari untuk melihat nilai lengkap (tooltip)
///  - batang periode berjalan "bernapas" (glow berdenyut halus)
/// Data selalu dari server; widget ini hanya menggambar.
class SalesBarChart extends StatefulWidget {
  final List<String> labels;
  final List<double> values; // nilai rupiah asli
  final List<String> shortTexts; // "610k"
  final List<String> fullTexts; // "Rp610.000"
  final int peakIndex; // -1 bila tidak ada
  final int currentIndex;

  const SalesBarChart({
    super.key,
    required this.labels,
    required this.values,
    required this.shortTexts,
    required this.fullTexts,
    required this.peakIndex,
    required this.currentIndex,
  });

  @override
  State<SalesBarChart> createState() => _SalesBarChartState();
}

class _SalesBarChartState extends State<SalesBarChart> with TickerProviderStateMixin {
  late final AnimationController _grow;
  late final AnimationController _sel;
  late final AnimationController _pulse;
  int? _cur;
  int? _prev;

  @override
  void initState() {
    super.initState();
    _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
    _sel = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _grow.dispose();
    _sel.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _select(int? i) {
    if (i == _cur) return;
    HapticFeedback.selectionClick();
    setState(() {
      _prev = _cur;
      _cur = i;
    });
    _sel.forward(from: 0);
  }

  int _indexAt(double dx, double width) {
    final n = widget.labels.length;
    if (n == 0) return 0;
    return (dx / (width / n)).floor().clamp(0, n - 1).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    var maxV = 0.0;
    for (final v in widget.values) {
      if (v > maxV) maxV = v;
    }
    if (maxV <= 0) maxV = 1;

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final i = _indexAt(d.localPosition.dx, w);
            _select(_cur == i ? null : i);
          },
          onHorizontalDragUpdate: (d) => _select(_indexAt(d.localPosition.dx, w)),
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(w, _ChartPainter.height),
              painter: _ChartPainter(
                base: base,
                labels: widget.labels,
                values: widget.values,
                shortTexts: widget.shortTexts,
                fullTexts: widget.fullTexts,
                peak: widget.peakIndex,
                current: widget.currentIndex,
                maxV: maxV,
                grow: _grow,
                sel: _sel,
                pulse: _pulse,
                cur: _cur,
                prev: _prev,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ChartPainter extends CustomPainter {
  static const double height = 202;
  static const double topA = 50; // ruang tooltip / label nilai
  static const double barH = 120;

  static const _navyDark = Color(0xFF131B2E);
  static const _orange = Color(0xFFFF6A13);

  final TextStyle base;
  final List<String> labels;
  final List<double> values;
  final List<String> shortTexts;
  final List<String> fullTexts;
  final int peak;
  final int current;
  final double maxV;
  final Animation<double> grow;
  final Animation<double> sel;
  final Animation<double> pulse;
  final int? cur;
  final int? prev;

  _ChartPainter({
    required this.base,
    required this.labels,
    required this.values,
    required this.shortTexts,
    required this.fullTexts,
    required this.peak,
    required this.current,
    required this.maxV,
    required this.grow,
    required this.sel,
    required this.pulse,
    required this.cur,
    required this.prev,
  }) : super(repaint: Listenable.merge([grow, sel, pulse]));

  TextPainter _tp(String text, double size, FontWeight weight, Color color) {
    return TextPainter(
      text: TextSpan(text: text, style: base.copyWith(fontSize: size, fontWeight: weight, color: color, height: 1.15)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }

  // skala sedikit non-linier: nilai kecil tetap terlihat, nilai pasti ada di tooltip
  double _frac(double v) => math.pow((v / maxV).clamp(0.0, 1.0), 0.72).toDouble();

  @override
  void paint(Canvas canvas, Size size) {
    final n = labels.length;
    if (n == 0) return;
    final slot = size.width / n;
    final barW = (slot * 0.56).clamp(16.0, 36.0).toDouble();
    final baseY = topA + barH;

    final selT = Curves.easeOutCubic.transform(sel.value);
    double emph(int i) => i == cur ? selT : (i == prev ? 1 - selT : 0.0);
    final dimAmt = cur != null ? selT : (prev != null ? 1 - selT : 0.0);

    final tops = List<double>.filled(n, baseY);

    for (var i = 0; i < n; i++) {
      final cx = slot * i + slot / 2;
      final e = emph(i);
      final w = barW + 6 * e;
      final left = cx - w / 2;
      final isCurrent = i == current;
      final isPeak = !isCurrent && i == peak;
      final alpha = 1 - 0.55 * dimAmt * (1 - e);

      // jalur (track) latar tiap batang
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(left, topA, w, barH), const Radius.circular(12)),
        Paint()..color = const Color(0xFFF1F2FD).withValues(alpha: alpha),
      );

      // animasi tumbuh berurutan + memantul halus
      final local = ((grow.value - i * (0.45 / n)) / 0.55).clamp(0.0, 1.0).toDouble();
      final g = Curves.easeOutBack.transform(local);

      if (values[i] <= 0) {
        // nilai 0: kapsul kecil di dasar
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(left, baseY - 5, w, 5), const Radius.circular(3)),
          Paint()..color = const Color(0xFFDDE2F8).withValues(alpha: alpha * local),
        );
      } else {
        var h = _frac(values[i]) * barH * g;
        h = math.max(h, 7.0 * local).clamp(0.0, barH).toDouble();
        final top = baseY - h;
        tops[i] = top;
        final r = math.min(12.0, math.min(w / 2, h / 2));
        final rrect = RRect.fromRectAndRadius(Rect.fromLTWH(left, top, w, h), Radius.circular(r));

        // glow: batang berjalan (berdenyut) & batang terpilih
        if (isCurrent || e > 0) {
          final p = isCurrent ? pulse.value : 0.0;
          final glow = (isCurrent ? _orange : _navyDark).withValues(alpha: ((0.20 + 0.20 * p + 0.15 * e) * local * alpha).clamp(0.0, 1.0));
          canvas.drawRRect(
            rrect.shift(const Offset(0, 5)),
            Paint()
              ..color = glow
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 + 6 * p),
          );
        }

        final List<Color> colors = isCurrent
            ? const [Color(0xFFFFA23A), Color(0xFFFF6A13), Color(0xFFEA580C)]
            : isPeak
                ? const [Color(0xFF334061), Color(0xFF1E2A44), _navyDark]
                : const [Color(0xFFE9ECFC), Color(0xFFD5DBF4), Color(0xFFC6CEF0)];
        canvas.drawRRect(
          rrect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: colors.map((c) => c.withValues(alpha: alpha)).toList(),
            ).createShader(rrect.outerRect),
        );

        // sapuan cahaya sekali lewat setelah batang selesai tumbuh
        final sp = ((grow.value - 0.72) / 0.28).clamp(0.0, 1.0).toDouble();
        if (sp > 0 && sp < 1) {
          final bandX = -40 + sp * (size.width + 80);
          if ((bandX - cx).abs() < w / 2 + 24) {
            final band = Rect.fromLTWH(bandX - 20, top, 40, h);
            canvas.save();
            canvas.clipRRect(rrect);
            canvas.drawRect(
              band,
              Paint()
                ..shader = LinearGradient(colors: [
                  Colors.white.withValues(alpha: 0),
                  Colors.white.withValues(alpha: 0.5 * alpha),
                  Colors.white.withValues(alpha: 0),
                ]).createShader(band),
            );
            canvas.restore();
          }
        }

        // kilau tipis di sisi kiri batang
        if (h > 22 && w >= 18) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(left + 4, top + 6, 2.5, h * 0.45), const Radius.circular(2)),
            Paint()..color = Colors.white.withValues(alpha: (isCurrent || isPeak ? 0.28 : 0.55) * alpha * local),
          );
        }
      }

      // label bawah (hari / minggu / bulan)
      final isSel = e > 0.5;
      final lc = isCurrent ? const Color(0xFFC2410C) : (isSel ? OpColors.navy : OpColors.brownText);
      final lp = _tp(labels[i], 10, FontWeight.w800, lc.withValues(alpha: alpha));
      lp.paint(canvas, Offset(cx - lp.width / 2, baseY + 8));
      if (isCurrent) {
        canvas.drawCircle(Offset(cx, baseY + 8 + lp.height + 5), 2, Paint()..color = _orange.withValues(alpha: alpha * local));
      }
    }

    // label nilai singkat di atas batang puncak & batang berjalan
    final fade = ((grow.value - 0.6) / 0.4).clamp(0.0, 1.0).toDouble();
    for (var i = 0; i < n; i++) {
      if (values[i] <= 0) continue;
      final isCurrent = i == current;
      final isPeak = !isCurrent && i == peak;
      if (!isCurrent && !isPeak) continue;
      final a = fade * (1 - emph(i)) * (1 - 0.55 * dimAmt);
      if (a <= 0.01) continue;
      final cx = slot * i + slot / 2;
      final tp = _tp(shortTexts[i], 10, FontWeight.w800, (isCurrent ? const Color(0xFFD97706) : OpColors.navy).withValues(alpha: a));
      tp.paint(canvas, Offset(cx - tp.width / 2, tops[i] - 17));
    }

    // tooltip batang terpilih
    for (final i in [prev, cur]) {
      if (i == null || i >= n) continue;
      final e = emph(i);
      if (e < 0.02 || values[i] <= 0 && i != cur) continue;
      _tooltip(canvas, size, slot * i + slot / 2, tops[i], i, e);
    }
  }

  void _tooltip(Canvas canvas, Size size, double cx, double barTop, int i, double e) {
    final t1 = _tp(fullTexts[i], 10.5, FontWeight.w800, Colors.white.withValues(alpha: e));
    final t2 = _tp(labels[i], 8.5, FontWeight.w600, const Color(0xFFB8C0D9).withValues(alpha: e));
    final bw = math.max(t1.width, t2.width) + 20;
    final bh = t1.height + t2.height + 10;
    final bx = (cx - bw / 2).clamp(0.0, math.max(0.0, size.width - bw)).toDouble();
    final by = barTop - 11 - bh + (1 - e) * 8;
    final rect = RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(10));

    canvas.drawRRect(
      rect.shift(const Offset(0, 3)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18 * e)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    final bubble = Paint()..color = _navyDark.withValues(alpha: e);
    canvas.drawRRect(rect, bubble);

    final ax = cx.clamp(bx + 10, bx + bw - 10).toDouble();
    canvas.drawPath(
      Path()
        ..moveTo(ax - 5, by + bh - 0.5)
        ..lineTo(ax + 5, by + bh - 0.5)
        ..lineTo(ax, by + bh + 5)
        ..close(),
      bubble,
    );

    t1.paint(canvas, Offset(bx + (bw - t1.width) / 2, by + 4));
    t2.paint(canvas, Offset(bx + (bw - t2.width) / 2, by + 4 + t1.height + 1));
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => true;
}
