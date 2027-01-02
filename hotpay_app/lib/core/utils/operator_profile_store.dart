import 'package:flutter/foundation.dart';
import '../services/api_service.dart';

/// Menyimpan foto & nama operator yang sedang login agar AppBar di seluruh
/// halaman operator ikut diperbarui otomatis saat foto profil diubah/dihapus.
class OperatorProfileStore extends ChangeNotifier {
  OperatorProfileStore._();

  static final OperatorProfileStore instance = OperatorProfileStore._();

  String avatarUrl = '';
  String name = '';
  bool _loaded = false;
  Future<void>? _pending;

  void load(Map<String, dynamic> data) {
    if (data.isEmpty) return;
    final nextAvatar = data['avatar_url']?.toString() ?? avatarUrl;
    final nextName = data['name']?.toString() ?? name;
    final changed = nextAvatar != avatarUrl || nextName != name || !_loaded;
    avatarUrl = nextAvatar;
    name = nextName;
    _loaded = true;
    if (changed) notifyListeners();
  }

  Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    return _pending ??= _fetch();
  }

  Future<void> _fetch() async {
    try {
      final p = await ApiService.getOperatorProfile();
      if (p.isNotEmpty) load(p);
    } finally {
      _pending = null;
    }
  }

  void clear() {
    avatarUrl = '';
    name = '';
    _loaded = false;
    _pending = null;
    notifyListeners();
  }
}
