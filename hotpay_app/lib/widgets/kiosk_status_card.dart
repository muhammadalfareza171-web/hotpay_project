import 'package:flutter/material.dart';
import '../core/services/api_service.dart';
import '../core/theme/app_colors.dart';

class KioskStatusView extends StatelessWidget {
  final String kioskName;
  final String statusText;
  final bool isOnline;
  final bool isLoading;

  const KioskStatusView({
    super.key,
    required this.kioskName,
    required this.statusText,
    required this.isOnline,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color bg = isLoading
        ? Colors.white
        : (isOnline ? AppColors.kioskBannerBg : const Color(0xFFFEF2F2));
    final Color border = isLoading
        ? AppColors.border
        : (isOnline ? AppColors.kioskBannerBorder : const Color(0xFFFECACA));
    final Color accent = isLoading
        ? AppColors.textMuted
        : (isOnline ? AppColors.success : AppColors.danger);
    final Color badgeBg = isLoading
        ? AppColors.surfaceSecondary
        : (isOnline ? AppColors.kioskBannerBorder : AppColors.dangerLight);
    final Color badgeText = isLoading
        ? AppColors.textLight
        : (isOnline ? const Color(0xFF047857) : const Color(0xFFB91C1C));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Icon Container
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Icon(
                isOnline || isLoading
                    ? Icons.smart_toy_rounded
                    : Icons.cloud_off_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Info Texts
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        kioskName,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  statusText,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textLight,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Online / Offline Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isLoading ? 'CEK...' : (isOnline ? 'ONLINE' : 'OFFLINE'),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: badgeText,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu status kios: nama, lokasi, dan status online diambil dari database (tabel machines).
class KioskStatusCard extends StatefulWidget {
  const KioskStatusCard({super.key});

  @override
  State<KioskStatusCard> createState() => _KioskStatusCardState();
}

class _KioskStatusCardState extends State<KioskStatusCard> {
  Map<String, dynamic>? _machine;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await ApiService.getPrimaryMachine();
    if (!mounted) return;
    setState(() {
      _machine = m;
      _failed = m == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = _machine;
    if (m == null) {
      return KioskStatusView(
        kioskName: 'Kios HotPay',
        statusText: _failed ? 'Status kios tidak dapat dimuat' : 'Memuat status kios...',
        isOnline: false,
        isLoading: !_failed,
      );
    }

    final online = m['is_online'] == true;
    final name = m['machine_name']?.toString() ?? 'Kios HotPay';
    final location = m['location']?.toString() ?? '';

    return KioskStatusView(
      kioskName: location.isEmpty ? name : '$name • $location',
      statusText: online ? 'Mesin terhubung • QRIS aktif & siap saji' : 'Mesin sedang offline',
      isOnline: online,
    );
  }
}
