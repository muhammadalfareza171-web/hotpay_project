import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/operator_profile_store.dart';
import '../../../widgets/press_bounce.dart';

/// Bottom sheet edit foto profil operator.
/// Operator hanya bisa mengganti/menghapus foto profil; nama, email, nomor HP,
/// dan kata sandi akun operator dikelola developer.
class EditOperatorProfileDialog extends StatefulWidget {
  final Map<String, dynamic> operatorData;

  const EditOperatorProfileDialog({
    super.key,
    required this.operatorData,
  });

  /// Mengembalikan Map `{avatar_url, ...}` jika foto berhasil diperbarui, atau `null` jika batal.
  static Future<Map<String, dynamic>?> show(
    BuildContext context, {
    required Map<String, dynamic> operatorData,
  }) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditOperatorProfileDialog(operatorData: operatorData),
    );
  }

  @override
  State<EditOperatorProfileDialog> createState() =>
      _EditOperatorProfileDialogState();
}

class _EditOperatorProfileDialogState extends State<EditOperatorProfileDialog> {
  static const Color _ink = Color(0xFF1E1E2C);

  Uint8List? _photo;
  bool _photoRemoved = false;
  bool _saving = false;
  String? _error;

  String get _currentAvatarUrl =>
      widget.operatorData['avatar_url']?.toString() ?? '';

  /// Ada foto kustom yang bisa dihapus: foto baru dipilih, atau foto uploaded di server.
  bool get _hasCustomPhoto =>
      _photo != null ||
      (!_photoRemoved && _currentAvatarUrl.startsWith('http'));

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 800,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _photoRemoved = false;
        _error = null;
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() => _error =
          'Fitur foto belum aktif. Hentikan aplikasi lalu jalankan ulang (bukan Hot Reload/Restart).');
    } on PlatformException catch (e) {
      debugPrint('pickImage PlatformException: ${e.code} ${e.message}');
      if (!mounted) return;
      setState(() => _error = e.code.contains('denied')
          ? 'Izin ditolak. Aktifkan izin kamera/galeri di Pengaturan HP.'
          : 'Tidak bisa membuka foto (${e.code}).');
    } catch (e) {
      debugPrint('pickImage error: $e');
      if (!mounted) return;
      setState(() => _error = 'Tidak bisa membuka foto. Coba lagi.');
    }
  }

  void _showPhotoOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 24),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _photoOption(
                  icon: Icons.photo_library_outlined,
                  label: 'Pilih dari Galeri',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickPhoto(ImageSource.gallery);
                  },
                ),
                _photoOption(
                  icon: Icons.photo_camera_outlined,
                  label: 'Ambil Foto',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickPhoto(ImageSource.camera);
                  },
                ),
                if (_hasCustomPhoto)
                  _photoOption(
                    icon: Icons.delete_outline_rounded,
                    label: 'Hapus Foto',
                    color: AppColors.danger,
                    onTap: () {
                      Navigator.pop(sheetContext);
                      setState(() {
                        _photo = null;
                        _photoRemoved = true;
                        _error = null;
                      });
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _photoOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color color = _ink,
  }) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      onTap: onTap,
    );
  }

  Future<void> _save() async {
    if (_saving) return;

    final newPhoto = _photo;
    final remove = _photoRemoved && newPhoto == null;
    if (newPhoto == null && !remove) {
      setState(() => _error = 'Pilih foto profil baru terlebih dahulu.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final res = await ApiService.updateOperatorAvatar(
      photo: newPhoto,
      removePhoto: remove,
    );
    if (!mounted) return;

    if (!res.ok) {
      setState(() {
        _saving = false;
        _error = res.message;
      });
      return;
    }

    final updated = <String, dynamic>{
      ...widget.operatorData,
      ...res.dataMap,
    };
    OperatorProfileStore.instance.load(updated);
    Navigator.pop(context, updated);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final name = widget.operatorData['name']?.toString() ?? '-';
    final phone = widget.operatorData['phone']?.toString() ?? '-';
    return Container(
      margin: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 36),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFDCE0F5),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Edit Foto Profil',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: _ink,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Hanya foto profil yang dapat diubah dari aplikasi',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: Color(0xFFE9ECFF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Preview avatar operator (bisa diketuk untuk ganti foto)
            Center(
              child: PressBounce(
                child: GestureDetector(
                  onTap: _saving ? null : _showPhotoOptions,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFFFE3D0),
                            width: 4,
                          ),
                          color: const Color(0xFFF3F4FA),
                        ),
                        child: ClipOval(
                          child: _buildPreview(),
                        ),
                      ),
                      Positioned(
                        right: 2,
                        bottom: 2,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text(
                'Ketuk foto untuk mengganti atau menghapus',
                style: TextStyle(fontSize: 11.5, color: Colors.black54),
              ),
            ),
            const SizedBox(height: 20),

            // Info akun (read-only; dikelola developer)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF6F7FC),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.person_outline_rounded,
                          size: 16, color: Colors.black54),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.phone_android_rounded,
                          size: 16, color: Colors.black54),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          phone,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Nama, email, nomor HP, dan kata sandi akun operator dikelola developer.',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.black45,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB71C1C),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 20),
            PressBounce(
              enabled: !_saving,
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _showPhotoOptions,
                  icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: const Text(
                    'Ganti Foto Profil',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF3F4FA),
                    foregroundColor: _ink,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            PressBounce(
              enabled: !_saving,
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Simpan Foto',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview() {
    if (_photo != null) {
      return Image.memory(
        _photo!,
        fit: BoxFit.cover,
        width: 112,
        height: 112,
      );
    }
    final url = _currentAvatarUrl;
    if (!_photoRemoved && url.startsWith('http')) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        width: 112,
        height: 112,
        errorBuilder: (_, _, _) => _fallbackAvatar(),
      );
    }
    if (!_photoRemoved && url.startsWith('assets/')) {
      return Image.asset(
        url,
        fit: BoxFit.cover,
        width: 112,
        height: 112,
        errorBuilder: (_, _, _) => _fallbackAvatar(),
      );
    }
    return _fallbackAvatar();
  }

  Widget _fallbackAvatar() => Image.asset(
        'assets/images/operator.jpg',
        fit: BoxFit.cover,
        width: 112,
        height: 112,
        errorBuilder: (_, _, _) => const Icon(
          Icons.person_rounded,
          size: 56,
          color: Color(0xFF8D3B00),
        ),
      );
}
