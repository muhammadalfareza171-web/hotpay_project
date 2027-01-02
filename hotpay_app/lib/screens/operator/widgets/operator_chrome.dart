import 'package:flutter/material.dart';
import '../../../core/theme/operator_theme.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/operator_profile_store.dart';
import '../../../widgets/hotpay_logo.dart';
import '../profile_operator_screen.dart';

/// Warna khusus tampilan operator (sesuai desain).
class OpColors {
  OpColors._();
  static const brown = Color(0xFF8A4B14);
  static const brownText = Color(0xFF5D4E46);
  static const navy = Color(0xFF1E293B);
  static const ink = Color(0xFF1E2022);
  static const lavender = Color(0xFFF1F2FD);
  static const lavenderDeep = Color(0xFFE3E7FB);
  static const peach = Color(0xFFFFE3D6);
  static const orange = Color(0xFFFF6A13);
  static const mint = Color(0xFFB8F5DC);
  static const mintText = Color(0xFF047857);
}

/// App bar operator: panah kembali (bila bisa), logo HotPay + "DASHBOARD OPERATOR",
/// lonceng dengan titik oranye saat ada notifikasi belum dibaca, dan avatar profil.
class OperatorAppBar extends StatelessWidget implements PreferredSizeWidget {
  final bool hasUnread;
  final VoidCallback? onBell;

  const OperatorAppBar({super.key, this.hasUnread = false, this.onBell});

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: AppColors.header,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Container(
        color: AppColors.header,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: 60,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  if (canPop) ...[
                    IconButton(
                      icon: const Icon(Icons.arrow_back_rounded, size: 24, color: AppColors.textPrimary),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.maybePop(context),
                    ),
                    const SizedBox(width: 12),
                  ],
                  const Expanded(
                    child: HotPayLogo(
                      iconSize: 24,
                      fontSize: 18,
                      showSubtitle: true,
                      subtitle: 'DASHBOARD OPERATOR',
                      subtitleColor: Color(0xFF6B5344),
                    ),
                  ),
                  InkWell(
                    onTap: onBell,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(Icons.notifications_none_rounded, size: 26, color: Color(0xFF3B2F2A)),
                          if (hasUnread)
                            Positioned(
                              right: 1,
                              top: 0,
                              child: Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: OpColors.orange,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.2),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const OperatorAvatarButton(size: 36),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatar profil operator di AppBar yang otomatis sinkron dengan [OperatorProfileStore].
class OperatorAvatarButton extends StatefulWidget {
  final double size;
  final VoidCallback? onTap;

  const OperatorAvatarButton({
    super.key,
    this.size = 34,
    this.onTap,
  });

  @override
  State<OperatorAvatarButton> createState() => _OperatorAvatarButtonState();
}

class _OperatorAvatarButtonState extends State<OperatorAvatarButton> {
  @override
  void initState() {
    super.initState();
    OperatorProfileStore.instance.ensureLoaded();
  }

  void _openProfile() {
    if (widget.onTap != null) {
      widget.onTap!();
      return;
    }
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => const ProfileOperatorScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) => SlideTransition(
          position: animation.drive(
            Tween(begin: const Offset(1, 0), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic)),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _fallback() => Container(
        width: widget.size,
        height: widget.size,
        color: OpColors.brown,
        child: Icon(
          Icons.person_outline_rounded,
          color: Colors.white,
          size: widget.size * 0.56,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _openProfile,
      child: ListenableBuilder(
        listenable: OperatorProfileStore.instance,
        builder: (context, _) {
          final url = OperatorProfileStore.instance.avatarUrl;
          Widget inner;
          if (url.startsWith('http')) {
            inner = Image.network(
              url,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _fallback(),
            );
          } else if (url.startsWith('assets/')) {
            inner = Image.asset(
              url,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _fallback(),
            );
          } else {
            inner = _fallback();
          }
          return Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: OpColors.brown,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1.5),
            ),
            child: ClipOval(child: inner),
          );
        },
      ),
    );
  }
}

/// Bottom nav operator: Dashboard | Stok | Pendapatan.
/// Dipakai di semua layar operator supaya bentuknya sama; [onTap] diisi tiap layar.
class OperatorBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const OperatorBottomNav({super.key, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -3))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              _item(0, Icons.dashboard_outlined, 'Dashboard'),
              _item(1, Icons.archive_outlined, 'Stok'),
              _item(2, Icons.trending_up_rounded, 'Pendapatan'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(int index, IconData icon, String label) {
    final active = index == currentIndex;
    final color = active ? OpColors.brown : OpColors.brownText;
    return Expanded(
      child: InkWell(
        onTap: () => onTap(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24, color: color),
              const SizedBox(height: 3),
              Text(label, style: TextStyle(fontSize: 11.5, fontWeight: active ? FontWeight.w800 : FontWeight.w700, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}


/// Membungkus kartu notifikasi / pop-up operator agar tepat di tengah layar
/// (vertikal & horizontal), bukan menempel ke atas atau bawah.
/// Mengetuk area kosong di luar kartu menutup pop-up.
class OpCenteredSheet extends StatelessWidget {
  final Widget child;
  const OpCenteredSheet({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return SizedBox.expand(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.maybePop(context),
        child: Padding(
          // sisakan ruang untuk app bar (atas) & bottom nav (bawah) agar kartu melayang di tengah
          padding: EdgeInsets.only(top: mq.padding.top + 72, bottom: mq.padding.bottom + 84),
          child: Center(
            child: GestureDetector(onTap: () {}, child: child),
          ),
        ),
      ),
    );
  }
}

/// Pop-up operator: muncul di TENGAH layar (memudar + membesar halus), bukan naik dari bawah.
/// Tertutup dengan: tombol X, ketuk area gelap di luar kartu, atau tombol Kembali.
class OpPopup {
  static Future<T?> show<T>(BuildContext context, {required WidgetBuilder builder}) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Tutup',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, a1, a2) => Material(type: MaterialType.transparency, child: OperatorTheme(child: builder(ctx))),
      transitionBuilder: (ctx, anim, secondary, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved), child: child),
        );
      },
    );
  }
}

/// Kerangka kartu pop-up standar: judul + tombol X di kepala, isi bisa di-scroll, footer tetap terlihat.
class OpDialogFrame extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing; // mis. lencana status, di sebelah tombol X
  final Widget child;
  final Widget? footer;

  const OpDialogFrame({super.key, required this.title, this.subtitle, this.trailing, required this.child, this.footer});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return SizedBox.expand(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.maybePop(context),
        child: SafeArea(
          child: Center(
            child: GestureDetector(
              onTap: () {},
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                constraints: BoxConstraints(maxWidth: 460, maxHeight: mq.size.height * 0.86),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F9FA),
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 30, offset: const Offset(0, 12))],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                if (subtitle != null) ...[
                                  const SizedBox(height: 2),
                                  Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
                                ],
                              ],
                            ),
                          ),
                          if (trailing != null) ...[trailing!, const SizedBox(width: 8)],
                          Tooltip(
                            message: 'Tutup',
                            child: InkWell(
                              onTap: () => Navigator.maybePop(context),
                              customBorder: const CircleBorder(),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: const BoxDecoration(color: Color(0xFFE9ECFF), shape: BoxShape.circle),
                                child: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF1E293B)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                        child: child,
                      ),
                    ),
                    if (footer != null) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: footer),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
