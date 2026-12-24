import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/hotpay_bottom_nav.dart';
import '../../core/services/api_service.dart';
import '../../core/utils/active_order.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/order_session.dart';
import '../../models/menu_item.dart';
import '../../widgets/hotpay_app_bar.dart';
import '../../widgets/app_image.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/stagger_reveal.dart';

class OrderCompletedScreen extends StatelessWidget {
  final MenuItem? item;

  const OrderCompletedScreen({super.key, this.item});

  @override
  Widget build(BuildContext context) {
    final foodItem = item ?? OrderSession.firstItem ?? MenuItem.empty;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const HotPayAppBar(
        showBackButton: false,
        showProfile: true,
      ),
      bottomNavigationBar: const HotPayBottomNav(currentIndex: 1),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Large Green Check Circle + Title
              StaggerReveal(
                index: 0,
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Title
                    const Text(
                      'PESANAN SELESAI',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textPrimary,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Subtitle
                    const Text(
                      'Makanan hangat kamu sudah keluar! Silakan santap selagi hangat dan nikmati harimu.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.black,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Prepared Food Card with 85°C badge
              StaggerReveal(
                index: 1,
                child: Container(
                  width: double.infinity,
                  height: 160,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: AppColors.softShadow,
                ),
                child: Stack(
                  children: [
                    AppImage(
                      assetPath: foodItem.photo,
                      placeholderLabel: foodItem.name,
                      width: double.infinity,
                      height: 160,
                      fit: BoxFit.cover,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    Positioned(
                      bottom: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.local_fire_department_rounded, size: 12, color: Colors.white),
                            SizedBox(width: 4),
                            Text(
                              '85°C Freshly Cooked',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ),
              const SizedBox(height: 16),

              // Pickup Instruction Banner (Peach)
              StaggerReveal(
                index: 2,
                child: Container(
                  width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF2E8),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFFD8BF), width: 1.2),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.arrow_downward_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'INSTRUKSI PENGAMBILAN',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                              letterSpacing: 0.5,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Ambil makanan pada baki bawah mesin',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Kompartemen Dispenser: ${OrderSession.slot}\nPintu Vending Mesin telah terbuka otomatis',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.black,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              ),
              const SizedBox(height: 16),

              // Transaction Proof Card
              StaggerReveal(
                index: 3,
                child: Container(
                  width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border, width: 1),
                  boxShadow: AppColors.softShadow,
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'BUKTI TRANSAKSI • LUNAS',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.success,
                            letterSpacing: 0.5,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSecondary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'QRIS ${OrderSession.orderLabel}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Divider(),
                    const SizedBox(height: 6),
                    _buildRow('No. Transaksi', OrderSession.orderLabel),
                    const SizedBox(height: 6),
                    _buildRow('Pesanan', '${OrderSession.quantity}x ${foodItem.name}'),
                    const SizedBox(height: 6),
                    _buildRow('Baki Pengambilan', OrderSession.slot),
                    const SizedBox(height: 6),
                    _buildRow('Waktu Penyelesaian', OrderSession.completedTime),
                    const SizedBox(height: 10),
                    const Divider(),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total Dibayar',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                        ),
                        Text(
                          CurrencyFormatter.format(OrderSession.totalFor(foodItem)),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ),
              const SizedBox(height: 20),

              // Selesai Button
              StaggerReveal(
                index: 4,
                child: CustomButton(
                text: 'SELESAI ✓',
                onPressed: () {
                  final code = OrderSession.orderCode;
                  ActiveOrder.markDismissed(code); // jangan dibuka lagi dari server
                  if (code.isNotEmpty) ApiService.acknowledgeOrder(code); // beri tahu server
                  OrderSession.reset();
                  ActiveOrder.clear(); // pesanan aktif selesai
                  Navigator.pushNamedAndRemoveUntil(context, '/main', (route) => false);
                },
              ),
              ),
              const SizedBox(height: 14),

              // Help Link -> halaman Bantuan
              GestureDetector(
                onTap: () {
                  Navigator.pushNamed(context, '/help');
                },
                behavior: HitTestBehavior.opaque,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 14, color: Colors.black),
                      SizedBox(width: 6),
                      Text(
                        'Ada kendala pada dispenser? Hubungi Bantuan',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(String title, String val) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 11.5, color: Colors.black),
        ),
        Text(
          val,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black),
        ),
      ],
    );
  }
}