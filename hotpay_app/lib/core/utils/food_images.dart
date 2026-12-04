/// Memilih foto makanan yang sesuai dengan menu yang dipesan.
///
/// - Foto yang diunggah operator (alamat http/https) dipakai apa adanya.
/// - Selain itu foto dicari dari nama menu ke folder assets/images, jadi
///   "Mie Sagu" selalu tampil dengan foto mie sagu (bukan ikon / foto lain),
///   termasuk di layar yang datanya dari server tanpa gambar.
class FoodImages {
  FoodImages._();

  static const _base = 'assets/images/';

  /// Foto lokal untuk [name], atau null bila menu tidak dikenal.
  static String? byName(String name) {
    final n = name.toLowerCase();
    if (n.contains('sagu')) return '${_base}mie sagu.jpg';
    if (n.contains('luti') || n.contains('gendang')) {
      if (n.contains('ayam')) return '${_base}luti gendang ayam.jpg';
      if (n.contains('ikan')) return '${_base}luti gendang ikan.jpg';
      return '${_base}luti gendang.jpg';
    }
    if (n.contains('tarempa')) {
      if (n.contains('seafood')) return '${_base}mie tarempa seafood.jpg';
      if (n.contains('ayam')) return '${_base}mie tarempa ayam.jpg';
      return '${_base}mie tarempa ori.jpg';
    }
    return null;
  }

  static String resolve(String name, String imageAsset) {
    final raw = imageAsset.trim();
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    return byName(name) ?? raw;
  }
}
