import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/places/data/datasources/overpass_data_source.dart';
import 'package:smart_travel_journal/features/places/data/datasources/place_local_data_source.dart';
import 'package:smart_travel_journal/features/places/data/models/place_model.dart';
import 'package:smart_travel_journal/features/places/data/repositories/place_repository_impl.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';

class FakeRemote implements PlaceRemoteDataSource {
  List<PlaceModel> result = <PlaceModel>[];
  Failure? failure;
  int calls = 0;
  LatLng? lastCenter;
  double? lastRadius;

  @override
  Future<Either<Failure, List<PlaceModel>>> fetchNearby({
    required LatLng center,
    required double radiusM,
  }) async {
    calls++;
    lastCenter = center;
    lastRadius = radiusM;
    return failure != null
        ? Left<Failure, List<PlaceModel>>(failure!)
        : Right<Failure, List<PlaceModel>>(result);
  }
}

class FakeLocal implements PlaceLocalDataSource {
  final Map<String, PlaceModel> places = <String, PlaceModel>{};
  final Map<String, int> areas = <String, int>{};

  @override
  Future<void> upsertAll(List<PlaceModel> list) async {
    for (final PlaceModel p in list) {
      places[p.id] = p;
    }
  }

  @override
  List<PlaceModel> all() => places.values.toList();

  @override
  int? areaFetchedAtMs(String areaKey) => areas[areaKey];

  @override
  Future<void> markAreaFetched(String areaKey, int atMs) async =>
      areas[areaKey] = atMs;
}

const LatLng origin = LatLng(10.7769, 106.7009);

/// Địa điểm cách [origin] khoảng [meters] mét về phía bắc.
PlaceModel place(String id, double meters) => PlaceModel(
      id: id,
      name: 'P$id',
      categoryId: 'ca_phe',
      latitude: 10.7769 + meters / 111320,
      longitude: 106.7009,
      fetchedAtMs: 0,
    );

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

void main() {
  late FakeRemote remote;
  late FakeLocal local;
  late DateTime now;
  late PlaceRepositoryImpl repo;

  setUp(() {
    remote = FakeRemote();
    local = FakeLocal();
    now = DateTime.utc(2026, 10, 11, 1);
    repo = PlaceRepositoryImpl(remote, local, clock: () => now);
  });

  Future<List<PlaceDistance>> near({double radius = 500, bool force = false}) async =>
      unwrap(await repo.getPlacesNear(origin, radius, forceRefresh: force));

  test('lần đầu: tải từ API, lưu lại và đánh dấu vùng đã tải', () async {
    remote.result = <PlaceModel>[place('near', 100)];

    final List<PlaceDistance> r = await near();

    expect(remote.calls, 1);
    expect(r.single.place.id, 'near');
    expect(local.places.containsKey('near'), isTrue);
    expect(local.areas, hasLength(1));
  });

  test('tâm tải được làm tròn 3 chữ số và bán kính cộng thêm lề 100 m', () async {
    await near(radius: 500);
    expect(remote.lastCenter, const LatLng(10.777, 106.701));
    expect(remote.lastRadius, 600);
  });

  test('lần sau trong hạn: không gọi lại API, vẫn trả dữ liệu đã lưu', () async {
    remote.result = <PlaceModel>[place('near', 100)];
    await near();

    now = now.add(const Duration(hours: 23));
    final List<PlaceDistance> r = await near();

    expect(remote.calls, 1);
    expect(r.single.place.id, 'near');
  });

  test('quá 24 giờ: tải lại', () async {
    remote.result = <PlaceModel>[place('near', 100)];
    await near();
    expect(remote.calls, 1);

    now = now.add(const Duration(hours: 25));
    await near();

    expect(remote.calls, 2);
  });

  test('forceRefresh: tải lại dù còn hạn', () async {
    remote.result = <PlaceModel>[place('near', 100)];
    await near();
    await near(force: true);
    expect(remote.calls, 2);
  });

  test('vùng khác (bán kính khác hoặc xa hơn): tải riêng', () async {
    remote.result = <PlaceModel>[place('near', 100)];
    await near(radius: 500);
    await near(radius: 1000);
    expect(remote.calls, 2);

    unwrap(await repo.getPlacesNear(const LatLng(10.7869, 106.7009), 500));
    expect(remote.calls, 3);
  });

  test('chỉ trả địa điểm trong bán kính, gần nhất trước', () async {
    remote.result = <PlaceModel>[
      place('far', 450),
      place('out', 900),
      place('near', 50),
    ];

    final List<PlaceDistance> r = await near(radius: 500);

    expect(r.map((PlaceDistance d) => d.place.id), <String>['near', 'far']);
    expect(r.first.distanceM, lessThan(r.last.distanceM));
  });

  test('địa điểm đã lưu từ lần tải trước vẫn có mặt ở lần sau (tích lũy)', () async {
    remote.result = <PlaceModel>[place('a', 100)];
    await near(radius: 500);

    remote.result = <PlaceModel>[place('b', 200)];
    final List<PlaceDistance> r = await near(radius: 1000);

    expect(r.map((PlaceDistance d) => d.place.id).toSet(), <String>{'a', 'b'});
  });

  test('API lỗi nhưng đã có dữ liệu lưu: trả dữ liệu lưu, không báo lỗi', () async {
    local.places['old'] = place('old', 100);
    remote.failure = const NetworkFailure('mất mạng');

    expect((await near()).single.place.id, 'old');
  });

  test('API lỗi và chưa có gì: trả lỗi', () async {
    remote.failure = const NetworkFailure('mất mạng');

    final Either<Failure, List<PlaceDistance>> r =
        await repo.getPlacesNear(origin, 500);

    expect(r.isLeft(), isTrue);
  });

  test('API lỗi không đánh dấu vùng đã tải, nên lần sau thử lại', () async {
    remote.failure = const NetworkFailure('mất mạng');
    await repo.getPlacesNear(origin, 500);
    expect(local.areas, isEmpty);

    remote.failure = null;
    remote.result = <PlaceModel>[place('a', 100)];
    await near();
    expect(remote.calls, 2);
  });

  test(
      'API trả danh sách rỗng: KHÔNG đánh dấu đã tải, lần sau thử lại '
      '(tránh nhớ một lần tải hụt suốt 24 giờ)', () async {
    remote.result = <PlaceModel>[];

    expect(await near(), isEmpty);
    expect(local.areas, isEmpty);

    remote.result = <PlaceModel>[place('a', 100)];
    expect((await near()).single.place.id, 'a');
    expect(remote.calls, 2);
    expect(local.areas, hasLength(1));
  });

  test('có dữ liệu rồi mới đánh dấu: lần sau trong hạn dùng dữ liệu đã lưu', () async {
    remote.result = <PlaceModel>[];
    await near(); // rỗng, chưa đánh dấu
    remote.result = <PlaceModel>[place('a', 100)];
    await near(); // có dữ liệu, đánh dấu
    expect(remote.calls, 2);

    await near(); // trong hạn
    expect(remote.calls, 2);
  });
}