import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// Membungkus tombol / area sentuh apa pun supaya terasa "kena tekan":
/// - saat jari menekan, tombol mengecil cepat (0.94) + getar halus
/// - saat jari dilepas, tombol memantul balik dengan efek pegas (spring)
///
/// Pakai [Listener] jadi tidak merebut gestur dari tombol di dalamnya
/// (ripple, onTap, onPressed tetap jalan seperti biasa).
///
/// Contoh:
/// ```dart
/// PressBounce(
///   child: ElevatedButton(onPressed: simpan, child: const Text('Simpan')),
/// )
/// ```
class PressBounce extends StatefulWidget {
  final Widget child;

  /// Kalau false (mis. tombol sedang disabled / loading) animasi tidak jalan.
  final bool enabled;

  /// Seberapa kecil tombol saat ditekan (0.94 = 94%).
  final double pressedScale;

  /// Getar halus saat ditekan (butuh hp fisik untuk terasa).
  final bool haptics;

  /// Lama animasi mengecil saat ditekan.
  final Duration pressDuration;

  /// Kekakuan pegas saat memantul balik. Makin besar makin cepat.
  final double stiffness;

  /// Redaman pegas. Makin kecil makin banyak pantulan (mantul).
  final double damping;

  const PressBounce({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.94,
    this.haptics = true,
    this.pressDuration = const Duration(milliseconds: 90),
    this.stiffness = 520,
    this.damping = 13,
  });

  @override
  State<PressBounce> createState() => _PressBounceState();
}

class _PressBounceState extends State<PressBounce>
    with SingleTickerProviderStateMixin {
  // unbounded supaya nilai pegas boleh lewat 1.0 (efek mantul).
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  late SpringDescription _spring = SpringDescription(
    mass: 0.6,
    stiffness: widget.stiffness,
    damping: widget.damping,
  );

  bool _pressed = false;

  @override
  void didUpdateWidget(covariant PressBounce oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stiffness != widget.stiffness ||
        oldWidget.damping != widget.damping) {
      _spring = SpringDescription(
        mass: 0.6,
        stiffness: widget.stiffness,
        damping: widget.damping,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent _) {
    if (!widget.enabled || _pressed) return;
    _pressed = true;
    if (widget.haptics) HapticFeedback.lightImpact();
    _controller.animateTo(
      widget.pressedScale,
      duration: widget.pressDuration,
      curve: Curves.easeOutCubic,
    );
  }

  void _release() {
    if (!_pressed) return;
    _pressed = false;
    _controller.animateWith(
      SpringSimulation(
        _spring,
        _controller.value,
        1.0,
        0.0, // kecepatan awal 0 -> dilepas lalu memantul
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final scale = _controller.value;
          // Hindari Transform saat idle supaya tidak bikin layer baru terus-menerus.
          if ((scale - 1.0).abs() < 0.0005) return child!;
          return Transform.scale(
            scale: scale,
            alignment: Alignment.center,
            child: child,
          );
        },
      ),
    );
  }
}
