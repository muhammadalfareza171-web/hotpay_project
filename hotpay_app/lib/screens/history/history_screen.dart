import 'package:flutter/material.dart';
import '../../core/utils/order_session.dart';
import '../../core/utils/profile_store.dart';
import '../../core/utils/active_order.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../models/menu_item.dart';
import '../../models/order_model.dart';
import '../../core/services/api_service.dart';
import '../../widgets/hotpay_app_bar.dart';
import '../../widgets/app_image.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/press_bounce.dart';
import '../../widgets/stagger_reveal.dart';
import '../../widgets/shimmer_box.dart';
import '../../widgets/empty_state_view.dart';
import '../menu/menu_detail_sheet.dart';
import '../menu/out_of_stock_dialog.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  static final ValueNotifier<int> _refreshTick = ValueNotifier<int>(0);

  /// Minta riwayat + ringkasan dimuat ulang (dipanggil saat tab Riwayat dibuka,
  /// karena layar ini disimpan di IndexedStack dan tidak dibangun ulang).
  static void refresh() => _refreshTick.value++;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  // Warna sesuai desain
  static const Color _bg = AppColors.background;
  static const Color _panel = Color(0xFFEEEDFB);
  static const Color _ink = Color(0xFF1E1B3A);
  static const Color _peach = Color(0xFFFFDCC8);
  static const Color _brown = Color(0xFF7A3E1D);
  static const Color _mint = Color(0xFFD7F7E5);
  static const Color _mintText = Color(0xFF047857);

  String _selectedFilter = 'Semua';
  final List<String> _filters = ['Semua', 'Selesai', 'Diproses'];
  final _searchController = TextEditingController();
  List<OrderModel> _realOrders = [];
  bool _isLoading = true;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _fetchHistory();
    _refreshProfile();
    HistoryScreen._refreshTick.addListener(_onRefreshRequested);
  }

  void _onRefreshRequested() {
    _fetchHistory(silent: true);
    _refreshProfile();
  }

  void _refreshProfile() {
    ApiService.getUserProfile().then((u) {
      if (u != null && mounted) setState(() => ProfileStore.instance.load(u));
    });
  }

  /// [silent] = tanpa spinner (daftar lama tetap tampil sampai data baru tiba).
  Future<void> _fetchHistory({bool silent = false}) async {
    if (!silent) setState(() => _isLoading = true);
    final orders = await ApiService.getOrderHistory(filter: _selectedFilter);
    if (mounted) {
      setState(() {
        _loadFailed = orders == null;
        if (orders != null) _realOrders = orders;
        _isLoading = false;
      });
    }
  }

  /// Total pesanan = jumlah riwayat milik pelanggan (server menghitung dengan aturan yang sama
  /// dengan daftar riwayat). Daftar yang sudah dimuat jadi cadangan bila profil belum tiba.
  int get _totalOrders {
    final fromProfile = ProfileStore.instance.totalOrders;
    return fromProfile > _realOrders.length ? fromProfile : _realOrders.length;
  }

  /// Menu paling sering dipesan (jumlah porsi terbanyak). '-' bila belum ada pesanan.
  String get _favoriteMenu {
    final fromProfile = ProfileStore.instance.favoriteMenu;
    if (fromProfile.isNotEmpty && fromProfile != '-') return fromProfile;

    final qtyByMenu = <String, int>{};
    for (final order in _realOrders) {
      for (final line in order.items) {
        final name = line.item.name;
        if (name.isEmpty || name == '-') continue;
        qtyByMenu[name] = (qtyByMenu[name] ?? 0) + line.quantity;
      }
    }
    if (qtyByMenu.isEmpty) return '-';
    return qtyByMenu.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  @override
  void dispose() {
    HistoryScreen._refreshTick.removeListener(_onRefreshRequested);
    _searchController.dispose();
    super.dispose();
  }

  /// Pesanan yang masih berjalan menurut status di database.
  bool _isInProgress(OrderModel order) {
    return order.status == OrderStatus.pendingPayment ||
        order.status == OrderStatus.cooking ||
        order.status == OrderStatus.ready;
  }

  String _firstItemName(OrderModel order) =>
      order.items.isEmpty ? '-' : order.items.first.item.name;

  List<OrderModel> get _filteredOrders {
    final query = _searchController.text.trim().toLowerCase();
    return _realOrders.where((order) {
      final inProgress = _isInProgress(order);
      if (_selectedFilter == 'Selesai' && inProgress) return false;
      if (_selectedFilter == 'Diproses' && !inProgress) return false;
      if (query.isEmpty) return true;
      final name = _firstItemName(order).toLowerCase();
      return name.contains(query) ||
          order.orderId.toString().toLowerCase().contains(query);
    }).toList();
  }

  List<BoxShadow> get _cardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final orders = _filteredOrders;

    return Scaffold(
      backgroundColor: _bg,
      appBar: const HotPayAppBar(
        showBackButton: false,
        showProfile: true,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async {
            await _fetchHistory(silent: true);
            _refreshProfile();
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StaggerReveal(
                      index: 0,
                      child: ListenableBuilder(
                        listenable: ProfileStore.instance,
                        builder: (context, _) => _buildSummaryCard(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    StaggerReveal(index: 1, child: _buildActiveBanner()),
                    const SizedBox(height: 18),
                    StaggerReveal(index: 2, child: _buildSearchBar()),
                    const SizedBox(height: 14),
                    StaggerReveal(index: 3, child: _buildFilters()),
                    const SizedBox(height: 18),
                    const Text(
                      'Riwayat Pesanan',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_isLoading)
                      const Column(
                        children: [
                          HistoryCardSkeleton(),
                          HistoryCardSkeleton(),
                          HistoryCardSkeleton(),
                        ],
                      )
                    else if (orders.isEmpty)
                      EmptyStateView(
                        icon: _loadFailed
                            ? Icons.wifi_off_rounded
                            : Icons.receipt_long_outlined,
                        title: _loadFailed
                            ? 'Riwayat Tidak Dapat Dimuat'
                            : 'Belum Ada Riwayat Pesanan',
                        message: _loadFailed
                            ? 'Periksa koneksi internet Anda lalu coba muat ulang.'
                            : (_searchController.text.trim().isNotEmpty
                                ? 'Tidak ditemukan transaksi yang cocok dengan "${_searchController.text.trim()}".'
                                : 'Pesanan yang Anda lakukan di mesin akan tampil di sini.'),
                        accentColor:
                            _loadFailed ? AppColors.danger : AppColors.primary,
                        actionLabel: _loadFailed ? 'Coba Lagi' : null,
                        onAction: _loadFailed ? _fetchHistory : null,
                      )
                    else
                      for (var i = 0; i < orders.length; i++)
                        StaggerReveal(
                          key: ValueKey('hist_${_selectedFilter}_${orders[i].orderId}_$i'),
                          index: i + 4,
                          child: _buildOrderCard(orders[i]),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // =====================================================
  // KARTU RINGKASAN USER
  // =====================================================

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: _cardShadow,
      ),
      child: Column(
        children: [
          Row(
            children: [
              ProfileAvatar(
                radius: 26,
                photo: ProfileStore.instance.photo,
                photoUrl: ProfileStore.instance.avatarUrl,
                initials: ProfileStore.instance.initials,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Halo, ${ProfileStore.instance.name.isEmpty ? 'Pelanggan' : ProfileStore.instance.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ID: ${ProfileStore.instance.id.isEmpty ? '-' : ProfileStore.instance.id}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              // SESUAIKAN nama route profil dengan MaterialApp kamu.
              Material(
                color: _panel,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.pushNamed(context, '/profile'),
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(
                      Icons.manage_accounts_outlined,
                      size: 20,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  children: [
                    const Text(
                      'Total Pesanan',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$_totalOrders',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        'Menu Favorit',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _favoriteMenu,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // BANNER PESANAN AKTIF
  // =====================================================

  Widget _buildActiveBanner() {
    final active = ActiveOrder.current.value;
    if (active == null) return const SizedBox.shrink();
    final activeName = active.item.name;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _peach,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Flexible(
                      child: Text(
                        'SEDANG DIPANASKAN (85°C)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: _brown,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer_outlined, size: 12, color: _brown),
                    SizedBox(width: 4),
                    Text(
                      '1 Menit Lagi',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: _brown,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeName,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.storefront_outlined,
                            size: 13, color: AppColors.textLight),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '${OrderSession.slot} • ${OrderSession.kiosk}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.soup_kitchen_rounded,
                  size: 28,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: 0.8,
              minHeight: 6,
              color: AppColors.primary,
              backgroundColor: Colors.white.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: PressBounce(
              child: ElevatedButton(
                onPressed: () => Navigator.pushNamed(context, '/order-preparing'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Pantau Live Status',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(Icons.arrow_forward_rounded, size: 17),
                ],
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // SEARCH & FILTER
  // =====================================================

  Widget _buildSearchBar() {
    return TextField(
      controller: _searchController,
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 13.5, color: _ink),
      decoration: InputDecoration(
        hintText: 'Cari riwayat transaksi atau menu...',
        hintStyle: const TextStyle(
          fontSize: 13.5,
          color: AppColors.textMuted,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 20,
          color: AppColors.textMuted,
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.2),
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return Row(
      children: [
        for (int i = 0; i < _filters.length; i++) ...[
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedFilter = _filters[i]),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _filters[i] == _selectedFilter ? _ink : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _filters[i],
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _filters[i] == _selectedFilter
                        ? Colors.white
                        : _ink,
                  ),
                ),
              ),
            ),
          ),
          if (i != _filters.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }

  // =====================================================
  // KARTU RIWAYAT
  // =====================================================

  Widget _buildOrderCard(OrderModel order) {
    final hasItems = order.items.isNotEmpty;
    final item = hasItems ? order.items.first.item : MenuItem.empty;
    final quantity = hasItems ? order.items.first.quantity : 1;
    final inProgress = _isInProgress(order);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: id + waktu + status
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: order.orderId,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                          TextSpan(
                            text: ' • ${order.orderTime}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textLight,
                            ),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.storefront_outlined,
                            size: 12, color: AppColors.textMuted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${order.kioskName} • ${order.kioskLocation}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildStatusPill(inProgress),
            ],
          ),
          const SizedBox(height: 12),

          // Panel item
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppImage(
                  assetPath: item.photo,
                  placeholderLabel: item.name,
                  width: 48,
                  height: 48,
                  borderRadius: BorderRadius.circular(10),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.name} (${quantity}x)',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: _ink,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _mint,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: const Color(0xFFA7E6C4),
                            width: 0.8,
                          ),
                        ),
                        child: const Text(
                          'QRIS • Lunas',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: _mintText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    CurrencyFormatter.format(order.totalAmount),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Tombol aksi
          Row(
            children: [
              Expanded(
                child: _actionButton(
                  label: 'Unduh E-Struk',
                  icon: Icons.receipt_long_outlined,
                  background: _panel,
                  foreground: _ink,
                  // Kirim seluruh pesanan agar struk berisi data transaksi asli.
                  onTap: () => Navigator.pushNamed(
                    context,
                    '/receipt',
                    arguments: order,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: inProgress
                    ? _actionButton(
                        label: 'Pantau Status',
                        icon: Icons.arrow_forward_rounded,
                        iconAtEnd: true,
                        background: const Color(0xFF9A3F00),
                        foreground: Colors.white,
                        onTap: () {
                          OrderSession.orderCode = order.orderCode;
                          OrderSession.order = order;
                          if (hasItems) {
                            OrderSession.quantity = quantity;
                            ActiveOrder.start(item);
                          }
                          Navigator.pushNamed(
                            context,
                            '/order-preparing',
                            arguments: hasItems ? item : null,
                          );
                        },
                      )
                    : _actionButton(
                        label: 'Pesan Lagi',
                        icon: Icons.replay_rounded,
                        background: AppColors.primary,
                        foreground: Colors.white,
                        onTap: () {
                          if (!item.isAvailable) {
                            OutOfStockDialog.show(context, item);
                            return;
                          }
                          MenuDetailSheet.show(context, item);
                        },
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill(bool inProgress) {
    if (inProgress) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.35),
          ),
        ),
        child: const Text(
          'Sedang Disiapkan',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _mint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF86DDB0), width: 1),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_outline_rounded,
              size: 12, color: _mintText),
          SizedBox(width: 4),
          Text(
            'Selesai',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: _mintText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color background,
    required Color foreground,
    required VoidCallback onTap,
    bool iconAtEnd = false,
  }) {
    final iconWidget = Icon(icon, size: 16);
    final text = Flexible(
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
      ),
    );

    return SizedBox(
      height: 42,
      child: PressBounce(
        child: ElevatedButton(
          onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: iconAtEnd
              ? [text, const SizedBox(width: 6), iconWidget]
              : [iconWidget, const SizedBox(width: 6), text],
        ),
      ),
      ),
    );
  }
}