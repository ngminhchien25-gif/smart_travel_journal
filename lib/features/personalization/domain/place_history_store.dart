import '../../notes/domain/entities/note_category.dart';
import '../../places/domain/entities/place_event.dart';
import 'place_history.dart';

/// Lịch sử hoạt động trên máy, mỗi địa điểm một mục. Khác với hàng đợi gửi lên máy chủ (bị xóa sau khi gửi),
/// lịch sử này ở lại để cá nhân hóa, và chỉ mất khi người dùng xóa.
abstract interface class PlaceHistoryStore {
  Future<void> record(PlaceEvent event, {NoteCategory? category});

  /// Mọi mục hợp lệ (bỏ qua mục hỏng).
  List<PlaceHistoryEntry> all();

  Future<void> clear();
}
