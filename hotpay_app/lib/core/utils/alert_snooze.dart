/// Menunda banner peringatan stok di dashboard operator (tombol "Tunda 15 Menit").
/// Hanya menyembunyikan banner sementara; notifikasi di server tetap tersimpan.
class AlertSnooze {
  AlertSnooze._();

  static DateTime? _until;

  static bool get isActive => _until != null && DateTime.now().isBefore(_until!);

  static void snooze([Duration d = const Duration(minutes: 15)]) {
    _until = DateTime.now().add(d);
  }
}
