import 'package:latlong2/latlong.dart';

import '../../notes/domain/entities/note_category.dart';
import '../domain/place_search_index.dart';
import 'datasources/place_local_data_source.dart';

/// Dựng chỉ mục tìm kiếm từ địa điểm đã lưu trên máy (gồm cả dữ liệu tải sẵn) rồi tìm trên đó.
/// Chỉ mục dựng lúc cần dùng lần đầu; gọi [rebuild] sau khi dữ liệu tải sẵn vừa được nạp xong.
class PlaceSearchService {
  PlaceSearchService(this._local);

  final PlaceLocalDataSource _local;
  PlaceSearchIndex? _index;

  PlaceSearchIndex _ensure() => _index ??= PlaceSearchIndex(
        _local.all().map((m) => m.toEntity()),
      );

  void rebuild() => _index = null;

  int get size => _ensure().size;

  List<SearchHit> search(
    String query, {
    LatLng? near,
    Set<NoteCategory>? categories,
    int limit = 20,
  }) =>
      _ensure().search(query, near: near, categories: categories, limit: limit);
}
