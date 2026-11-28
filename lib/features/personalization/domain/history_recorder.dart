import 'dart:async';

import '../../notes/domain/entities/note_category.dart';
import '../../places/domain/entities/place_event.dart';
import 'place_history_store.dart';

/// Nhận mỗi sự kiện vừa được [PlaceEventLogger] ghi và cộng vào lịch sử trên máy. Không bao giờ ném lỗi:
/// cá nhân hóa chỉ là phần phụ, không được làm hỏng việc ghi sự kiện hay giao diện.
class PlaceHistoryRecorder {
  PlaceHistoryRecorder({
    required PlaceHistoryStore store,
    NoteCategory? Function(String placeId)? categoryOf,
  })  : _store = store,
        _categoryOf = categoryOf;

  final PlaceHistoryStore _store;
  final NoteCategory? Function(String placeId)? _categoryOf;

  /// Dùng làm `PlaceEventLogger.onLogged`.
  void onEvent(PlaceEvent event) => unawaited(record(event));

  Future<void> record(PlaceEvent event) async {
    try {
      await _store.record(event, category: _categoryOf?.call(event.placeId));
    } on Object {
      // bỏ qua
    }
  }
}
