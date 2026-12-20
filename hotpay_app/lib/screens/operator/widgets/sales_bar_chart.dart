import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'operator_chrome.dart';

/// Chart batang penjualan operator (digambar langsung di kanvas supaya animasi mulus 60fps).
///
/// Efek yang langsung hidup TANPA perlu disentuh:
///  - batang tumbuh berurutan dengan efek memantul halus
///  - garis rata-rata & target "tergambar" dari kiri ke kanan
///  - kilau cahaya menyapu seluruh batang secara berkala
///  - batang periode berjalan: glow berdenyut, riak "live", dan percikan api naik
///  - batang puncak: mahkota kecil yang bergoyang halus
///  - tooltip nilai muncul otomatis di batang periode berjalan
///
/// Interaksi: ketuk batang atau geser jari untuk melihat nilai lengkap (tooltip).
/// Data selalu dari server; widget ini hanya menggambar.
class SalesBarChart extends StatefulWidget {
  final List<String> labels;
  final List<double> values; // nilai rupiah asli
  final List<String> shortTexts; // "610k"
  final List<String> fullTexts; // "Rp610.000"
  final int peakIndex; // -1 bila tidak ada
  final int currentIndex;
  final double? average; // garis rata-rata (rupiah), null = tidak digambar
  final double? target; // garis target (rupiah), null = tidak digambar

  const SalesBarChart({
    super.key,
    required this.labels,
    required this.values,
    required this.shortTexts,
    required this.fullTexts,
    required this.peakIndex,
    required this.currentIndex,
    this.average,
    this.target,
  });

  @override
  State<SalesBarChart> createState() => _SalesBarChartState();
}

class _SalesBarChartState extends State<SalesBarChart> with TickerProviderStateMixin {
  late final AnimationController _grow; // tumbuh sekali di awal
  late final AnimationController _sel; // transisi pilihan sentuhan
  late final AnimationController _pulse; // denyut glow
  late final AnimationController _loop; // siklus ambient (kilau, api, ripple, mahkota)
  late final AnimationController _tip; // tooltip otomatis di batang berjalan
  int? _cur;
  int? _prev;
  bool _hover = false; // kursor mouse (laptop) sedang di atas chart

  @override
  void initState() {
    super.initState();
    _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
    _sel = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);
    _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 4800))..repeat();
    _tip = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
    _grow.forward().then((_) {
      if (mounted) _tip.forward();
    });
  }

  @override
  void dispose() {
    _grow.dispose();
    _sel.dispose();
    _pulse.dispose();
    _loop.dispose();
    _tip.dispose();
    super.dispose();
  }

  void _select(int? i) {
    if (i == _cur) return;
    if (!_hover) HapticFeedback.selectionClick();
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
    final n = widget.labels.length;
    final current = n == 0 ? 0 : widget.currentIndex.clamp(0, n - 1).toInt();

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          // Laptop: cukup arahkan kursor, efek langsung muncul tanpa klik.
          onHover: (e) {
            _hover = true;
            _select(_indexAt(e.localPosition.dx, w));
          },
          onExit: (_) {
            if (_hover) {
              _hover = false;
              _select(null);
            }
          },
          child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final i = _indexAt(d.localPosition.dx, w);
            _select(_hover ? i : (_cur == i ? null : i));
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
                current: current,
                maxV: maxV,
                average: widget.average,
                target: widget.target,
                grow: _grow,
                sel: _sel,
                pulse: _pulse,
                loop: _loop,
                tip: _tip,
                cur: _cur,
                prev: _prev,
              ),
            ),
          ),
        ),
        );
      },
    );
  }
}

class _ChartPainter extends CustomPainter {
  static const double height = 206;
  static const double topA = 54; // ruang tooltip / label nilai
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
  final double? average;
  final double? target;
  final Animation<double> grow;
  final Animation<double> sel;
  final Animation<double> pulse;
  final Animation<double> loop;
  final Animation<double> tip;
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
    required this.average,
    required this.target,
    required this.grow,
    required this.sel,
    required this.pulse,
    required this.loop,
    required this.tip,
    required this.cur,
    required this.prev,
  }) : super(repaint: Listenable.merge([grow, sel, pulse, loop, tip]));

  TextPainter _tp(String text, double size, FontWeight weight, Color color) {
    return TextPainter(
      text: TextSpan(text: text, style: base.copyWith(fontSize: size, fontWeight: weight, color: color, height: 1.15)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }

  // skala sedikit non-linier: nilai kecil tetap terlihat, nilai pasti ada di tooltip
  double _frac(double v) => math.pow((v / maxV).clamp(0.0, 1.0), 0.72).toDouble();

  void _dashedLine(Canvas canvas, double x1, double x2, double y, Paint paint, {double dash = 5, double gap = 4}) {
    var x = x1;
    while (x < x2) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + dash, x2), y), paint);
      x += dash + gap;
    }
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var k = 0; k < 10; k++) {
      final rad = k.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + k * math.pi / 5;
      final p = Offset(c.dx + rad * math.cos(a), c.dy + rad * math.sin(a));
      if (k == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = labels.length;
    if (n == 0) return;
    final slot = size.width / n;
    final barW = (slot * 0.56).clamp(16.0, 36.0).toDouble();
    final baseY = topA + barH;
    final loopT = loop.value;

    final selT = Curves.easeOutCubic.transform(sel.value);
    double emph(int i) => i == cur ? selT : (i == prev ? 1 - selT : 0.0);
    final dimAmt = cur != null ? selT : (prev != null ? 1 - selT : 0.0);

    // tooltip otomatis (batang berjalan) memudar saat pengguna memilih batang lain (ease-out)
    final tipT = Curves.easeOutCubic.transform(tip.value);
    final autoE = tipT * (cur != null ? (1 - selT) : (prev != null ? selT : 1.0));

    final tops = List<double>.filled(n, baseY);

    // ---- kolom sorot di belakang batang yang ditunjuk (hover / sentuh) ----
    for (var i = 0; i < n; i++) {
      final e = emph(i);
      if (e < 0.02) continue;
      final cx = slot * i + slot / 2;
      final colRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - slot / 2 + 2, topA - 6, slot - 4, barH + 34),
        const Radius.circular(14),
      );
      canvas.drawRRect(
        colRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              (i == current ? _orange : const Color(0xFF6366F1)).withValues(alpha: 0.02 * e),
              (i == current ? _orange : const Color(0xFF6366F1)).withValues(alpha: 0.13 * e),
            ],
          ).createShader(colRect.outerRect),
      );
    }

    // ---- garis bantu halus (grid) + garis rata-rata & target ----
    final gridPaint = Paint()
      ..color = const Color(0xFFE3E7FB).withValues(alpha: 0.9)
      ..strokeWidth = 1;
    for (final f in const [0.0, 0.5, 1.0]) {
      _dashedLine(canvas, 0, size.width, baseY - f * barH, gridPaint, dash: 3, gap: 5);
    }
    final lineP = Curves.easeOutCubic.transform(((grow.value - 0.25) / 0.75).clamp(0.0, 1.0).toDouble());
    if (lineP > 0) {
      final lineEnd = size.width * lineP;
      final avg = average;
      if (avg != null && avg > 0) {
        final y = baseY - _frac(avg) * barH;
        _dashedLine(
          canvas,
          0,
          lineEnd,
          y,
          Paint()
            ..color = _orange.withValues(alpha: 0.75)
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round,
        );
      }
      final tgt = target;
      if (tgt != null && tgt > 0) {
        final y = baseY - _frac(tgt) * barH;
        _dashedLine(
          canvas,
          0,
          lineEnd,
          y,
          Paint()
            ..color = _navyDark.withValues(alpha: 0.55)
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round,
          dash: 2,
          gap: 4,
        );
      }
    }

    // kilau yang menyapu semua batang secara berkala (jeda di akhir siklus)
    final sweepT = (loopT / 0.55).clamp(0.0, 1.0).toDouble();
    final sweepOn = grow.value > 0.85 && loopT < 0.55;
    final bandX = -50 + Curves.easeOutCubic.transform(sweepT) * (size.width + 100);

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

      // animasi tumbuh berurutan dengan jeda stagger 50ms per batang & kurva ease-out
      final stagger = math.min(50.0 / 1200.0, 0.45 / n);
      final span = (1.0 - stagger * (n - 1)).clamp(0.45, 1.0);
      final local = ((grow.value - i * stagger) / span).clamp(0.0, 1.0).toDouble();
      final g = Curves.easeOutCubic.transform(local);

      if (values[i] <= 0) {
        // nilai 0: kapsul kecil di dasar
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(left, baseY - 5, w, 5), const Radius.circular(3)),
          Paint()..color = const Color(0xFFDDE2F8).withValues(alpha: alpha * local),
        );
      } else {
        var h = _frac(values[i]) * barH * g;
        h = math.max(h, 7.0 * local).clamp(0.0, barH).toDouble();
        // batang berjalan "bernapas" halus
        if (isCurrent && grow.value >= 1) {
          h = (h + math.sin(loopT * 2 * math.pi * 2) * 1.6).clamp(7.0, barH).toDouble();
        }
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
        } else if (isPeak) {
          // batang puncak: bayangan lembut permanen
          canvas.drawRRect(
            rrect.shift(const Offset(0, 4)),
            Paint()
              ..color = _navyDark.withValues(alpha: 0.16 * local * alpha)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
          );
        }

        final List<Color> colors = isCurrent
            ? const [Color(0xFFFFB04D), Color(0xFFFF6A13), Color(0xFFEA580C)]
            : isPeak
                ? const [Color(0xFF3A4A70), Color(0xFF1E2A44), _navyDark]
                : const [Color(0xFFEDEFFD), Color(0xFFD5DBF4), Color(0xFFC3CBEE)];
        canvas.drawRRect(
          rrect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: colors.map((c) => c.withValues(alpha: alpha)).toList(),
            ).createShader(rrect.outerRect),
        );

        // tutup terang tipis di ujung atas batang
        if (h > 14) {
          canvas.save();
          canvas.clipRRect(rrect);
          canvas.drawRect(
            Rect.fromLTWH(left, top, w, 6),
            Paint()..color = Colors.white.withValues(alpha: (isCurrent || isPeak ? 0.22 : 0.45) * alpha * local),
          );
          canvas.restore();
        }

        // kilau menyapu (berulang)
        if (sweepOn && (bandX - cx).abs() < w / 2 + 26) {
          final band = Rect.fromLTWH(bandX - 22, top, 44, h);
          canvas.save();
          canvas.clipRRect(rrect);
          canvas.drawRect(
            band,
            Paint()
              ..shader = LinearGradient(colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: (isCurrent || isPeak ? 0.55 : 0.75) * alpha),
                Colors.white.withValues(alpha: 0),
              ]).createShader(band),
          );
          canvas.restore();
        }

        // kilau tipis di sisi kiri batang
        if (h > 22 && w >= 18) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(left + 4, top + 8, 2.5, h * 0.42), const Radius.circular(2)),
            Paint()..color = Colors.white.withValues(alpha: (isCurrent || isPeak ? 0.28 : 0.55) * alpha * local),
          );
        }

        // ---- efek khusus batang berjalan: riak "live" + percikan api naik ----
        if (isCurrent && grow.value >= 1) {
          final ripT = (loopT * 2) % 1.0;
          canvas.drawCircle(
            Offset(cx, top),
            4 + 13 * ripT,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..color = _orange.withValues(alpha: (1 - ripT) * 0.55 * alpha),
          );
          canvas.drawCircle(Offset(cx, top), 3.2, Paint()..color = Colors.white.withValues(alpha: 0.95 * alpha));

          for (var k = 0; k < 4; k++) {
            final ph = (loopT * 3 + k * 0.25) % 1.0;
            final dx = math.sin((ph + k) * 5.1) * (w * 0.32);
            final py = top - 4 - ph * 34;
            final a = (1 - ph) * 0.9 * alpha;
            canvas.drawCircle(
              Offset(cx + dx, py),
              1.2 + (1 - ph) * 1.4,
              Paint()
                ..color = Color.lerp(const Color(0xFFFFD27A), _orange, ph)!.withValues(alpha: a)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
            );
          }
        }
      }

      // label bawah (hari / minggu / bulan)
      final isSel = e > 0.5;
      final lc = isCurrent ? const Color(0xFFC2410C) : (isSel ? OpColors.navy : OpColors.brownText);
      final lp = _tp(labels[i], 10, FontWeight.w800, lc.withValues(alpha: alpha));
      lp.paint(canvas, Offset(cx - lp.width / 2, baseY + 8));
      if (isCurrent) {
        final dotR = 2.0 + pulse.value * 0.9;
        canvas.drawCircle(Offset(cx, baseY + 8 + lp.height + 5), dotR, Paint()..color = _orange.withValues(alpha: alpha * local));
      }
    }

    // area tooltip yang sedang tampil: label lain tidak boleh menimpanya
    final avoid = <Rect>[];
    for (final i in [prev, cur]) {
      if (i == null || i >= n) continue;
      if (emph(i) > 0.15 && (values[i] > 0 || i == cur)) avoid.add(_tooltipRect(size, slot * i + slot / 2, tops[i], i).inflate(3));
    }
    if (autoE > 0.15 && current < n && values[current] > 0) {
      avoid.add(_tooltipRect(size, slot * current + slot / 2, tops[current], current).inflate(3));
    }

    // label nilai singkat di atas batang (semua bila sedikit batang, selain itu puncak & berjalan)
    final fade = ((grow.value - 0.6) / 0.4).clamp(0.0, 1.0).toDouble();
    final showAll = n <= 8;
    for (var i = 0; i < n; i++) {
      if (values[i] <= 0) continue;
      final isCurrent = i == current;
      final isPeak = !isCurrent && i == peak;
      if (!showAll && !isCurrent && !isPeak) continue;
      var a = fade * (1 - emph(i)) * (1 - 0.55 * dimAmt);
      if (isCurrent) a *= (1 - autoE); // tooltip otomatis menggantikan label
      if (a <= 0.01) continue;
      final cx = slot * i + slot / 2;
      final Color c = isCurrent ? const Color(0xFFD97706) : (isPeak ? OpColors.navy : OpColors.brownText);
      final big = isCurrent || isPeak;
      final tp = _tp(shortTexts[i], big ? 10 : 9, big ? FontWeight.w800 : FontWeight.w700, c.withValues(alpha: a));
      final bob = isPeak ? math.sin(loopT * 2 * math.pi) * 0.8 : 0.0;
      final labelY = tops[i] - 17 + bob;
      final box = Rect.fromLTWH(cx - tp.width / 2 - 3, labelY - 1, tp.width + 6, tp.height + 2);
      // bila bertabrakan dengan tooltip, label disembunyikan (tooltip sudah memuat nilainya)
      if (avoid.any((r) => r.overlaps(box))) continue;
      // latar putih tipis supaya garis rata-rata/target tidak menembus tulisan
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(6)),
        Paint()..color = Colors.white.withValues(alpha: 0.88 * a),
      );
      if (isPeak) {
        _star(canvas, Offset(cx, box.top - 5), 4.0, Paint()..color = const Color(0xFFFFB020).withValues(alpha: a));
      }
      tp.paint(canvas, Offset(cx - tp.width / 2, labelY));
    }

    // tooltip batang terpilih (sentuhan)
    for (final i in [prev, cur]) {
      if (i == null || i >= n) continue;
      final e = emph(i);
      if (e < 0.02 || values[i] <= 0 && i != cur) continue;
      _tooltip(canvas, size, slot * i + slot / 2, tops[i], i, e);
    }

    // tooltip otomatis di batang periode berjalan
    if (autoE > 0.02 && current < n && values[current] > 0) {
      _tooltip(canvas, size, slot * current + slot / 2, tops[current], current, autoE.clamp(0.0, 1.0).toDouble());
    }
  }

  /// Area yang dipakai tooltip (untuk menghindari tulisan lain menimpanya).
  Rect _tooltipRect(Size size, double cx, double barTop, int i) {
    final t1 = _tp(fullTexts[i], 10.5, FontWeight.w800, Colors.white);
    final t2 = _tp(labels[i], 8.5, FontWeight.w600, Colors.white);
    final bw = math.max(t1.width, t2.width) + 20;
    final bh = t1.height + t2.height + 10;
    final bx = (cx - bw / 2).clamp(0.0, math.max(0.0, size.width - bw)).toDouble();
    return Rect.fromLTWH(bx, barTop - 11 - bh, bw, bh + 6);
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
