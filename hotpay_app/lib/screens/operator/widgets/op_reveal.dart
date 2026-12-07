import 'package:flutter/material.dart';

/// Animasi masuk halus (fade + naik sedikit) untuk kartu/seksi layar operator.
/// [index] mengatur jeda bertahap supaya kartu muncul berurutan.
class OpReveal extends StatelessWidget {
  final int index;
  final Widget child;

  const OpReveal({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + index.clamp(0, 8) * 90),
      curve: Curves.easeOutCubic,
      builder: (context, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0).toDouble(),
        child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: c),
      ),
      child: child,
    );
  }
}
