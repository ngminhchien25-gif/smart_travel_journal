import '../../notes/domain/entities/note_category.dart';
import '../../places/domain/entities/place.dart';

/// Tra nhóm của một địa điểm theo mã. Dựng bảng một lần; gặp mã lạ thì dựng lại, nhưng không quá một lần mỗi
/// [refreshEvery] (để dữ liệu địa điểm mới nạp được thấy mà không tốn công mỗi sự kiện).
class PlaceCategoryLookup {
  PlaceCategoryLookup({
    required Iterable<Place> Function() places,
    DateTime Function()? clock,
    this.refreshEvery = const Duration(minutes: 1),
  })  : _places = places,
        _clock = clock ?? DateTime.now;

  final Iterable<Place> Function() _places;
  final DateTime Function() _clock;
  final Duration refreshEvery;

  Map<String, NoteCategory>? _map;
  DateTime? _builtAt;

  Map<String, NoteCategory> _build() {
    _builtAt = _clock();
    return <String, NoteCategory>{for (final Place p in _places()) p.id: p.category};
  }

  NoteCategory? call(String placeId) {
    try {
      final Map<String, NoteCategory> map = _map ??= _build();
      final NoteCategory? hit = map[placeId];
      if (hit != null) return hit;
      final DateTime? built = _builtAt;
      if (built != null && _clock().difference(built) >= refreshEvery) {
        return (_map = _build())[placeId];
      }
      return null;
    } on Object {
      return null;
    }
  }
}
