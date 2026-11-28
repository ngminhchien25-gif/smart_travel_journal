import 'package:latlong2/latlong.dart';

import '../../notes/domain/entities/note_category.dart';
import '../domain/entities/place.dart';
import '../../personalization/domain/preference_model.dart';
import '../domain/place_search_index.dart';
import 'datasources/place_local_data_source.dart';
import 'models/place_model.dart';

/// Dựng chỉ mục tìm kiếm từ địa điểm đã lưu trên máy (gồm cả dữ liệu tải sẵn) rồi tìm trên đó.
/// Chỉ mục tự dựng lại khi số địa điểm đã lưu thay đổi (ví dụ dữ liệu tải sẵn vừa nạp xong); gọi [rebuild] khi
/// nội dung đổi mà số lượng không đổi.
class PlaceSearchService {
  PlaceSearchService(this._local);

  final PlaceLocalDataSource _local;
  PlaceSearchIndex? _index;

  PlaceSearchIndex _ensure() {
    final List<PlaceModel> models = _local.all();
    final PlaceSearchIndex? current = _index;
    if (current != null && current.size == models.length) return current;
    return _index = PlaceSearchIndex(models.map((PlaceModel m) => m.toEntity()));
  }

  void rebuild() => _index = null;

  int get size => _ensure().size;

  /// Mọi địa điểm đã lưu (dùng cho tìm theo ý định).
  List<Place> get allPlaces => _ensure().places.toList(growable: false);

  List<SearchHit> search(
    String query, {
    LatLng? near,
    Set<NoteCategory>? categories,
    int limit = 20,
    PreferenceModel? preferences,
  }) =>
      _ensure().search(
        query,
        near: near,
        categories: categories,
        limit: limit,
        preferences: preferences,
      );
}
