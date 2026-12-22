import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'inventory_screen.dart';
import 'revenue_screen.dart';
import 'widgets/op_reveal.dart';
import '../../core/services/api_service.dart';
import '../../core/utils/operator_session.dart';
import '../../core/utils/session.dart';
import '../../core/utils/guest_mode.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/press_bounce.dart';

class ProfileOperatorScreen extends StatefulWidget {
  const ProfileOperatorScreen({super.key});

  @override
  State<ProfileOperatorScreen> createState() => _ProfileOperatorScreenState();
}

class _ProfileOperatorScreenState extends State<ProfileOperatorScreen> {
  Map<String, dynamic> _op = {};

  @override
  void initState() {
    super.initState();
    ApiService.getOperatorProfile().then((p) {
      if (mounted) setState(() => _op = p);
    });
  }

  Map<String, dynamic> get _kiosk {
    final list = _op['assigned_kiosks'];
    return (list is List && list.isNotEmpty && list.first is Map) ? Map<String, dynamic>.from(list.first as Map) : <String, dynamic>{};
  }

  @override
  Widget build(BuildContext context) {
    final kiosk = _kiosk;
    final online = kiosk['status']?.toString() == 'Online';
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: AppColors.header,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: Column(
          children: [
            // ==========================================
            // 1. App Bar Dengan Header Menyatu Penuh
            // ==========================================
            Container(
              color: AppColors.header,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.black87),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Image.asset('assets/images/logo.jpeg', height: 32, errorBuilder: (c, e, s) => const Icon(Icons.local_fire_department, color: Colors.orange, size: 32)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text('HotPay', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                const SizedBox(width: 4),
                                Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF00C853), shape: BoxShape.circle)),
                              ],
                            ),
                            const Text('PROFILE OPERATOR', style: TextStyle(fontSize: 9, color: Colors.black54, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      const Icon(Icons.notifications_outlined, color: Color(0xFFD84315), size: 28),
                      const SizedBox(width: 12),
                      const CircleAvatar(
                        backgroundColor: Color(0xFF8D3B00),
                        radius: 16,
                        child: Icon(Icons.person, color: Colors.white, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ==========================================
            // 2. Konten Utama
            // ==========================================
            Expanded(
              child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // --- KARTU PROFIL UTAMA ---
                      OpReveal(
                        index: 0,
                        child: Container(
                          padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.white, Color(0xFFFFF6EE)], // Gradien putih ke krem/orange lembut
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 15, offset: const Offset(0, 5))],
                        ),
                        child: Row(
                          children: [
                            // Avatar dengan indikator online
                            Stack(
                              alignment: Alignment.bottomRight,
                              children: [
                                Container(
                                  width: 70, height: 70,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 3),
                                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 8)],
                                    image: const DecorationImage(
                                      // Ganti dengan foto asli jika ada
                                      image: AssetImage('assets/images/profile_siti.jpeg'), 
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  // Fallback icon jika image tidak ditemukan
                                  child: const Icon(Icons.person, color: Colors.transparent), 
                                ),
                                Container(
                                  width: 18, height: 18,
                                  decoration: BoxDecoration(color: const Color(0xFF00C853), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                                )
                              ],
                            ),
                            const SizedBox(width: 16),
                            // Info Profil
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(color: const Color(0xFF69FFA0), borderRadius: BorderRadius.circular(20)),
                                        child: const Row(
                                          children: [
                                            Icon(Icons.circle, color: Color(0xFF008940), size: 6),
                                            SizedBox(width: 4),
                                            Text('ON DUTY', style: TextStyle(color: Color(0xFF008940), fontSize: 9, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text('ID ${_op['id_operator'] ?? '-'}', style: TextStyle(color: Colors.black54, fontSize: 10, fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(_op['name']?.toString() ?? '-', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                                  Text(_op['phone']?.toString() ?? 'Operator', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF8D3B00)),
                                      const SizedBox(width: 4),
                                      Text(kiosk['location']?.toString().split(',').last.trim() ?? '-', style: TextStyle(color: Color(0xFF8D3B00), fontSize: 12, fontWeight: FontWeight.bold)),
                                    ],
                                  )
                                ],
                              ),
                            )
                          ],
                        ),
                      ),
                      ),
                      const SizedBox(height: 32),

                      // --- PERANGKAT & KIOS TERHUBUNG ---
                      OpReveal(
                        index: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Perangkat & Kios Terhubung', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))],
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(color: const Color(0xFFE8EEFE), borderRadius: BorderRadius.circular(6)),
                                  child: Text('${kiosk['kiosk_id'] ?? '-'}', style: TextStyle(color: Color(0xFF1E293B), fontSize: 11, fontWeight: FontWeight.w900)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: Text(kiosk['location']?.toString() ?? '-', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1E1E2C)))),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(color: online ? const Color(0xFF69FFA0) : const Color(0xFFFFCDD2), borderRadius: BorderRadius.circular(12)),
                                  child: Text(online ? 'Online' : 'Offline', style: TextStyle(color: online ? const Color(0xFF008940) : const Color(0xFFB71C1C), fontSize: 10, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(12)),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(children: [const Icon(Icons.thermostat, color: Color(0xFFD84315), size: 16), const SizedBox(width: 6), Text('Status: ${online ? 'Terhubung' : 'Terputus'}', style: TextStyle(fontSize: 12, color: Colors.grey.shade800))]),
                                  Row(children: [const Icon(Icons.inventory_2_outlined, color: Color(0xFFD84315), size: 16), const SizedBox(width: 6), Text('Kapasitas: ${kiosk['capacity_current'] ?? '-'}/${kiosk['capacity_max'] ?? '-'}', style: TextStyle(fontSize: 12, color: Colors.grey.shade800))]),
                                ],
                              ),
                            )
                          ],
                        ),
                      ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),

                      // --- ALAT & MANAJEMEN OPERATOR ---
                      OpReveal(
                        index: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Alat & Manajemen Operator', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                            const SizedBox(height: 12),
                            Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))],
                        ),
                        child: Column(
                          children: [
                            _buildListMenu(
                              icon: Icons.assignment_outlined,
                              iconColor: const Color(0xFFD84315),
                              iconBg: const Color(0xFFFFF0E5),
                              title: 'Form Edit & Tambah Menu',
                              subtitle: 'Edit dan tambah menu baru',
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const InventoryScreen(),
                                  ),
                                );
                              },
                            ),
                            const Padding(padding: EdgeInsets.symmetric(horizontal: 16.0), child: Divider(height: 1, thickness: 1, color: AppColors.surfaceSecondary)),
                            _buildListMenu(
                              icon: Icons.receipt_long_outlined,
                              iconColor: const Color(0xFF1E293B),
                              iconBg: const Color(0xFFE8EEFE),
                              title: 'Laporan Pendapatan',
                              subtitle: 'pembayaran QRIS & status dispense gagal',
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const RevenueScreen(),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),

                      // --- TOMBOL LOGOUT ---
                      OpReveal(
                        index: 3,
                        child: PressBounce(
                          child: ElevatedButton(
                        onPressed: () {
                          // Aksi Keluar Akun Operator -> Kembali ke Welcome/Login
                          OperatorSession.logout();
                          Session.expire();
                          GuestMode.exit();
                          Navigator.pushNamedAndRemoveUntil(
                            context,
                            '/home-splash',
                            (route) => false,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFEBEE), // Background merah muda
                          minimumSize: const Size(double.infinity, 56),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                          elevation: 0,
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.logout_rounded, color: Color(0xFF9B0000), size: 20), // Ikon merah tua
                            SizedBox(width: 8),
                            Text('Keluar dari Akun', style: TextStyle(color: Color(0xFF9B0000), fontSize: 16, fontWeight: FontWeight.w900)),
                          ],
                        ),
                      ),
                      ),
                      ),
                      
                      const SizedBox(height: 40),
                      // --- FOOTER INFO ---
                      const Center(
                        child: Column(
                          children: [
                            Text('HotPay Operator • v1.0 (Operator Edition)', style: TextStyle(color: Colors.black54, fontSize: 10, fontWeight: FontWeight.bold)),
                            SizedBox(height: 4),
                            Text('Enkripsi Hardware AES-256 Terhubung', style: TextStyle(color: Color(0xFF8D3B00), fontSize: 10, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

  // Widget Helper untuk List Menu (Alat & Manajemen)
  Widget _buildListMenu({
    required IconData icon, 
    required Color iconColor, 
    required Color iconBg, 
    required String title, 
    required String subtitle, 
    required VoidCallback onTap
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF1E1E2C))),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.black38),
          ],
        ),
      ),
    );
  }
}