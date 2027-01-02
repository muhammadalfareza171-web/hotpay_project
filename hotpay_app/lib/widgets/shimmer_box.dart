import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

/// Kotak shimmer animasi ringan tanpa dependensi tambahan untuk placeholder loading.
class ShimmerBox extends StatefulWidget {
  final double? width;
  final double height;
  final BorderRadius borderRadius;

  const ShimmerBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
  });

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final slide = _controller.value * 2 - 1;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius,
            gradient: LinearGradient(
              begin: Alignment(-1.2 + slide, -0.3),
              end: Alignment(1.2 + slide, 0.3),
              colors: const [
                Color(0xFFE9ECF3),
                Color(0xFFF6F7FB),
                Color(0xFFE9ECF3),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Skeleton placeholder berbentuk kartu menu agar transisi loading terasa halus.
class MenuCardSkeleton extends StatelessWidget {
  const MenuCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppColors.softShadow,
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBox(
            width: 104,
            height: 104,
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ShimmerBox(width: 78, height: 20, borderRadius: BorderRadius.all(Radius.circular(7))),
                    ShimmerBox(width: 44, height: 20, borderRadius: BorderRadius.all(Radius.circular(7))),
                  ],
                ),
                SizedBox(height: 10),
                ShimmerBox(width: 150, height: 16),
                SizedBox(height: 6),
                ShimmerBox(height: 12),
                SizedBox(height: 4),
                ShimmerBox(width: 120, height: 12),
                SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ShimmerBox(width: 74, height: 20),
                    ShimmerBox(width: 82, height: 34, borderRadius: BorderRadius.all(Radius.circular(24))),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton placeholder berbentuk kartu riwayat pesanan.
class HistoryCardSkeleton extends StatelessWidget {
  const HistoryCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppColors.softShadow,
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ShimmerBox(width: 110, height: 14),
              ShimmerBox(width: 72, height: 22, borderRadius: BorderRadius.all(Radius.circular(20))),
            ],
          ),
          SizedBox(height: 12),
          Row(
            children: [
              ShimmerBox(width: 56, height: 56, borderRadius: BorderRadius.all(Radius.circular(12))),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerBox(width: 145, height: 15),
                    SizedBox(height: 6),
                    ShimmerBox(width: 95, height: 12),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
