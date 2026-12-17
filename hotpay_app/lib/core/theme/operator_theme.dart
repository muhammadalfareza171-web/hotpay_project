import 'package:flutter/material.dart';

/// Pembungkus layar & sheet operator. Font mengikuti tema aplikasi,
/// sehingga sama persis dengan tampilan customer.
class OperatorTheme extends StatelessWidget {
  final Widget child;
  const OperatorTheme({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;
}
