import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/places/data/datasources/place_local_data_source.dart';
import 'package:smart_travel_journal/features/places/data/models/place_model.dart';
import 'package:smart_travel_journal/features/places/data/place_search_service.dart';

class FakeLocal implements PlaceLocalDataSource {
  final Map<String, PlaceModel> places = <String, PlaceModel>{};

  @override
  Future<void> upsertAll(List<PlaceModel> p) async {
    for (final PlaceModel x in p) {
      places[x.id] = x;
    }
  }

  @override
  List<PlaceModel> all() => places.values.toList();

  @override
  int? areaFetchedAtMs(String key) => null;

  @override
  Future<void> markAreaFetched(String key, int atMs) async {}
}

PlaceModel pm(String id, String name, String cat) => PlaceModel(
      id: id, name: name, categoryId: cat, latitude: 10.78, longitude: 106.7, fetchedAtMs: 0,
    );

void main() {
  late FakeLocal local;

  setUp(() {
    local = FakeLocal()
      ..places['way/2'] = pm('way/2', 'Nhà thờ Đức Bà', 'khac')
      ..places['node/1'] = pm('node/1', 'Cà phê Mười', 'ca_phe');
  });

  test('tìm được cả địa điểm thuộc nhóm "khác" (nhà thờ, trường học)', () {
    final PlaceSearchService s = PlaceSearchService(local);

    final hits = s.search('nha tho duc ba', near: const LatLng(10.78, 106.7));

    expect(hits.single.place.id, 'way/2');
    expect(hits.single.distanceM, closeTo(0, 1));
  });

  test('số địa điểm đã lưu đổi (dữ liệu tải sẵn vừa nạp xong): chỉ mục tự dựng lại', () {
    final PlaceSearchService s = PlaceSearchService(local);
    expect(s.search('san vuon'), isEmpty);

    local.places['node/3'] = pm('node/3', 'Cà phê Sân Vườn', 'ca_phe');

    expect(s.search('san vuon').single.place.id, 'node/3');
  });

  test('nội dung đổi mà số lượng không đổi: cần rebuild để thấy', () {
    final PlaceSearchService s = PlaceSearchService(local);
    expect(s.search('quan moi'), isEmpty);

    local.places['node/1'] = pm('node/1', 'Quán Mới', 'ca_phe');
    expect(s.search('quan moi'), isEmpty); // chỉ mục cũ

    s.rebuild();

    expect(s.search('quan moi').single.place.id, 'node/1');
  });

  test('kích thước chỉ mục bằng số địa điểm đã lưu', () {
    expect(PlaceSearchService(local).size, 2);
  });
}
