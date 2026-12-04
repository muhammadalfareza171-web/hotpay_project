import 'package:flutter/foundation.dart';
import '../../models/user_profile.dart';

/// Menyimpan data profil pengguna yang sedang login. Sumber kebenaran adalah database;
/// store ini hanya cache tampilan. Halaman profil ikut diperbarui saat data berubah.
class ProfileStore extends ChangeNotifier {
  ProfileStore._();

  static final ProfileStore instance = ProfileStore._();

  String id = '';
  String name = '';
  String email = '';
  String phone = '';
  int totalOrders = 0;
  String favoriteMenu = '-';

  /// Email yang sudah tersimpan di server (untuk lencana "Terverifikasi").
  String verifiedEmail = '';

  /// URL foto dari server, dan foto yang baru dipilih (belum/sudah diunggah).
  String? avatarUrl;
  Uint8List? photo;

  /// Selalu timpa dengan data terbaru dari server (juga saat berganti akun).
  void load(UserProfile user) {
    id = user.id;
    name = user.name;
    phone = user.phone;
    email = user.email;
    verifiedEmail = user.email;
    totalOrders = user.totalOrders;
    favoriteMenu = user.favoriteMenu;
    avatarUrl = user.avatarUrl;
    photo = null;
    notifyListeners();
  }

  /// Foto yang baru dipilih pengguna, ditampilkan dari memori sampai data server dimuat ulang.
  void setLocalPhoto(Uint8List bytes) {
    photo = bytes;
    notifyListeners();
  }

  /// Hitung ulang dari daftar riwayat yang sudah dimuat (dipakai bila profil belum/gagal dimuat).
  void updateStats({required int totalOrders, String? favoriteMenu}) {
    if (this.totalOrders == totalOrders &&
        (favoriteMenu == null || this.favoriteMenu == favoriteMenu)) {
      return;
    }
    this.totalOrders = totalOrders;
    if (favoriteMenu != null) this.favoriteMenu = favoriteMenu;
    notifyListeners();
  }

  /// Kosongkan saat logout agar data akun lama tidak muncul di akun berikutnya.
  void clear() {
    id = '';
    name = '';
    email = '';
    phone = '';
    verifiedEmail = '';
    totalOrders = 0;
    favoriteMenu = '-';
    avatarUrl = null;
    photo = null;
    notifyListeners();
  }

  String get initials => initialsOf(name);

  static String initialsOf(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      final w = words.first;
      return w.substring(0, w.length >= 2 ? 2 : 1).toUpperCase();
    }
    return (words[0][0] + words[1][0]).toUpperCase();
  }
}
