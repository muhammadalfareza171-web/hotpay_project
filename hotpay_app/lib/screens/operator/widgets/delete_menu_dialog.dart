import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../widgets/press_bounce.dart';

/// Dialog konfirmasi + panggilan API hapus menu. Mengembalikan true bila menu terhapus/dinonaktifkan.
/// Menu yang sudah punya riwayat transaksi tidak dihapus permanen, tetapi dinonaktifkan
/// (slot dikosongkan) agar riwayat laporan tetap utuh — server yang memutuskan.
class DeleteMenuDialog {
  static Future<bool> confirmAndDelete(BuildContext context, {required int productId, required String name}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        icon: Container(
          padding: const EdgeInsets.all(14),
          decoration: const BoxDecoration(color: Color(0xFFFFE3E3), shape: BoxShape.circle),
          child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 28),
        ),
        title: const Text('Hapus menu ini?', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text(
          '"$name" akan dihapus dari kios dan slotnya dikosongkan. '
          'Jika menu sudah pernah terjual, menu hanya dinonaktifkan agar riwayat transaksi tetap aman.',
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          PressBounce(
            child: ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: const Text('Ya, Hapus', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return false;

    final messenger = ScaffoldMessenger.of(context);
    final res = await ApiService.operatorDeleteProduct(productId: productId);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(res.message), backgroundColor: res.ok ? Colors.green : Colors.red));
    return res.ok;
  }
}
