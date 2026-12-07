import 'dart:typed_data';
import '../services/api_service.dart';

/// Draf menu baru yang tersimpan di SERVER. Draf tidak tampil ke pelanggan dan tidak memakai slot
/// kios sampai diaktifkan (dijadikan menu utama). Bisa dilanjutkan dari perangkat mana pun.
class MenuDraft {
  final Map<String, dynamic> raw;
  const MenuDraft(this.raw);

  int get id => (raw['draft_id'] as num).toInt();
  String get name {
    final n = raw['product_name']?.toString().trim() ?? '';
    return n.isEmpty ? 'Menu tanpa nama' : n;
  }

  int get price => (raw['price'] as num?)?.toInt() ?? 0;
  int? get slotId => (raw['slot_id'] as num?)?.toInt();
  bool get hasImage => raw['has_image'] == true;
  DateTime get updatedAt => DateTime.tryParse(raw['updated_at']?.toString() ?? '')?.toLocal() ?? DateTime.now();

  /// Cukup lengkap untuk langsung diaktifkan tanpa membuka form.
  bool get isComplete => (raw['product_name']?.toString().trim().length ?? 0) >= 3 && price > 0 && slotId != null;
}

class MenuDraftStore {
  static Future<List<MenuDraft>> loadAll() async => (await ApiService.operatorGetDrafts()).map(MenuDraft.new).toList();

  static Future<ApiResult> save({int? id, required Map<String, String> fields, Uint8List? image}) =>
      ApiService.operatorSaveDraft(draftId: id, fields: fields, image: image);

  static Future<ApiResult> delete(int id) => ApiService.operatorDeleteDraft(id);

  static Future<ApiResult> publish({required int id, Map<String, String> fields = const {}, Uint8List? image}) =>
      ApiService.operatorPublishDraft(draftId: id, fields: fields, image: image);
}
