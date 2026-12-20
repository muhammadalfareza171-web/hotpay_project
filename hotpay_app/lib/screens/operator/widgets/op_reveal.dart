import 'package:flutter/material.dart';
import '../../../widgets/stagger_reveal.dart';

/// Animasi masuk halus (fade + naik sedikit) untuk kartu/seksi layar operator.
/// [index] mengatur jeda stagger 50ms per item dengan kurva ease-out.
class OpReveal extends StatelessWidget {
  final int index;
  final Widget child;

  const OpReveal({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    return StaggerReveal(
      index: index,
      child: child,
    );
  }
}
