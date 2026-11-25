import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/core/utils/either_x.dart';
import 'package:smart_travel_journal/features/places/data/datasources/overpass_data_source.dart';
import 'package:smart_travel_journal/features/places/data/datasources/place_local_data_source.dart';
import 'package:smart_travel_journal/features/places/data/models/place_model.dart';
import 'package:smart_travel_journal/features/places/data/place_seed_loader.dart';
import 'package:smart_travel_journal/features/places/data/repositories/place_repository_impl.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';

const LatLng here = LatLng(10.78, 106.70);

class FakeLocal implements PlaceLocalDataSource {
  final Map<String, PlaceModel> places = <String, PlaceModel>{};
  final Map<String, int> areas = <String, int>{};
  final List<int> chunkSizes = <int>[];

  @override
  Future<void> upsertAll(List<PlaceModel> p) async {
    chunkSizes.add(p.length);
    for (final PlaceModel x in p) {
      places[x.id] = x;
    }
  }

  @override
  List<PlaceModel> all() => places.values.toList();

  @override
  int? areaFetchedAtMs(String key) => areas[key];

  @override
  Future<void> markAreaFetched(String key, int atMs) async => areas[key] = atMs;
}

class MemoryMeta implements PlaceSeedMeta {
  int? v;
  SeedCoverage? c;

  @override
  int? version() => v;

  @override
  SeedCoverage? coverage() => c;

  @override
  Future<void> save(int version, SeedCoverage coverage) async {
    v = version;
    c = coverage;
  }
}

class FakeRemote implements PlaceRemoteDataSource {
  int calls = 0;
  Either<Failure, List<PlaceModel>> result =
      const Right<Failure, List<PlaceModel>>(<PlaceModel>[]);

  @override
  Future<Either<Failure, List<PlaceModel>>> fetchNearby({
    required LatLng center,
    required double radiusM,
  }) async {
    calls++;
    return result;
  }
}

String seed({int v = 1, List<Object?>? places, double radius = 10000}) =>
    jsonEncode(<String, Object?>{
      'v': v,
      'center': <double>[10.78, 106.7],
      'radius_m': radius,
      'places':
          places ??
          <Object?>[
            <Object?>['node/1', 'Quán A', 'ca_phe', 10.78, 106.7],
            <Object?>['way/2', 'Nhà hàng B', 'an_uong', 10.781, 106.701],
          ],
    });

List<String> ids(SeedData d) => <String>[
  for (final PlaceModel p in d.places) p.id,
];

PlaceModel pm(String id, double lat, double lon) => PlaceModel(
  id: id,
  name: 'P$id',
  categoryId: 'ca_phe',
  latitude: lat,
  longitude: lon,
  fetchedAtMs: 0,
);

void main() {
  group('parseSeed', () {
    test('tệp hợp lệ: đọc đủ địa điểm, phiên bản và vùng phủ', () {
      final SeedData d = parseSeed(seed(), 1000);

      expect(d.version, 1);
      expect(ids(d), <String>['node/1', 'way/2']);
      expect(d.skipped, 0);
      expect(d.coverage.radiusM, 10000);
      expect(d.places.first.fetchedAtMs, 1000);
    });

    test('cột thứ 6 (thẻ ảnh wd/cm do lớp links thêm) được bỏ qua, không làm mất địa điểm', () {
      final SeedData d = parseSeed(
        seed(
          places: <Object?>[
            <Object?>['node/1', 'Quán A', 'ca_phe', 10.78, 106.7],
            <Object?>[
              'way/2',
              'Nhà thờ',
              'tham_quan',
              10.781,
              106.701,
              <String, Object?>{'wd': 'Q123', 'cm': 'File:A.jpg'},
            ],
          ],
        ),
        0,
      );

      expect(ids(d), <String>['node/1', 'way/2']);
      expect(d.skipped, 0);
      expect(d.places.last.name, 'Nhà thờ');
      expect(d.places.last.categoryId, 'tham_quan');
    });

    test('bỏ các mục sai và đếm: trùng id, tên rỗng, nhóm lạ, tọa độ sai, thiếu cột, không phải danh sách', () {
      final SeedData d = parseSeed(
        seed(
          places: <Object?>[
            <Object?>['node/1', 'A', 'ca_phe', 10.78, 106.7],
            <Object?>['node/1', 'trùng', 'ca_phe', 10.78, 106.7],
            <Object?>['node/2', '  ', 'ca_phe', 10.78, 106.7],
            <Object?>['node/3', 'B', 'la_lung', 10.78, 106.7],
            <Object?>['node/4', 'C', 'ca_phe', 95.0, 106.7],
            <Object?>['node/5', 'D', 'ca_phe'],
            'không phải danh sách',
            <Object?>['node/6', 'E', 'an_uong', 10.79, 106.71],
          ],
        ),
        0,
      );

      expect(ids(d), <String>['node/1', 'node/6']);
      expect(d.skipped, 6);
    });

    test('tên được cắt khoảng trắng và giới hạn 120 ký tự', () {
      final SeedData d = parseSeed(
        seed(
          places: <Object?>[
            <Object?>['node/1', '  Quán A  ', 'ca_phe', 10.78, 106.7],
            <Object?>['node/2', 'x' * 300, 'ca_phe', 10.78, 106.7],
          ],
        ),
        0,
      );

      expect(d.places[0].name, 'Quán A');
      expect(d.places[1].name.length, 120);
    });

    test('JSON hỏng, thiếu phần đầu hoặc sai kiểu: ném FormatException', () {
      expect(() => parseSeed('{khong hop le', 0), throwsFormatException);
      expect(() => parseSeed('[]', 0), throwsFormatException);
      expect(
        () => parseSeed('{"v":1,"center":[1,2],"radius_m":5}', 0),
        throwsFormatException,
      );
      expect(
        () => parseSeed('{"v":"1","center":[1,2],"radius_m":5,"places":[]}', 0),
        throwsFormatException,
      );
    });
  });

  group('PlaceSeedLoader', () {
    late FakeLocal local;
    late MemoryMeta meta;
    String? asset;

    PlaceSeedLoader build({int chunk = 1500}) => PlaceSeedLoader(
      loadAsset: (String _) async {
        if (asset == null) throw StateError('không có tệp');
        return asset!;
      },
      local: local,
      meta: meta,
      chunkSize: chunk,
      clock: () => DateTime.utc(2026, 11, 5),
    );

    setUp(() {
      local = FakeLocal();
      meta = MemoryMeta();
      asset = seed();
    });

    test('lần đầu: nạp vào kho, ghi phiên bản và vùng phủ', () async {
      expect(await build().ensureSeeded(), SeedStatus.seeded);

      expect(local.places.keys, <String>['node/1', 'way/2']);
      expect(meta.v, 1);
      expect(meta.c?.radiusM, 10000);
      expect(
        local.places['node/1']!.fetchedAtMs,
        DateTime.utc(2026, 11, 5).millisecondsSinceEpoch,
      );
    });

    test('ghi theo từng đợt', () async {
      asset = seed(
        places: <Object?>[
          for (int i = 0; i < 5; i++)
            <Object?>['node/$i', 'P$i', 'ca_phe', 10.78, 106.7],
        ],
      );

      await build(chunk: 2).ensureSeeded();

      expect(local.chunkSizes, <int>[2, 2, 1]);
    });

    test(
      'lần sau cùng phiên bản: không ghi lại và không giải mã cả tệp',
      () async {
        await build().ensureSeeded();
        local.chunkSizes.clear();
        asset = '{"v":1,"places":HONG'; // chỉ đọc phiên bản ở đầu tệp

        expect(await build().ensureSeeded(), SeedStatus.upToDate);
        expect(local.chunkSizes, isEmpty);
      },
    );

    test('phiên bản mới: nạp lại', () async {
      await build().ensureSeeded();
      asset = seed(
        v: 2,
        places: <Object?>[
          <Object?>['node/9', 'Mới', 'ca_phe', 10.78, 106.7],
        ],
      );

      expect(await build().ensureSeeded(), SeedStatus.seeded);
      expect(meta.v, 2);
      expect(local.places.containsKey('node/9'), isTrue);
    });

    test(
      'không có tệp trong ứng dụng: bỏ qua, không lỗi, không ghi phiên bản',
      () async {
        asset = null;

        expect(await build().ensureSeeded(), SeedStatus.missing);
        expect(meta.v, isNull);
      },
    );

    test('tệp hỏng: báo hỏng, không ghi gì và không đánh dấu đã nạp', () async {
      asset = '{"v":5,"center":[1,2],"radius_m":5';

      expect(await build().ensureSeeded(), SeedStatus.invalid);
      expect(local.places, isEmpty);
      expect(meta.v, isNull);
    });
  });

  group('SeedCoverage', () {
    const SeedCoverage c = SeedCoverage(center: here, radiusM: 10000);

    test('truy vấn nằm trọn trong vùng thì được phủ', () {
      expect(c.covers(here, 500), isTrue);
      expect(
        c.covers(LatLng(here.latitude + 3000 / 111320.0, here.longitude), 500),
        isTrue,
      );
    });

    test('truy vấn chạm hoặc vượt biên vùng thì không được phủ', () {
      expect(
        c.covers(LatLng(here.latitude + 9800 / 111320.0, here.longitude), 500),
        isFalse,
      );
      expect(c.covers(const LatLng(11.5, 107.0), 500), isFalse);
      expect(c.covers(here, 10500), isFalse);
    });
  });

  group('HiveSeedMeta', () {
    late Directory dir;
    late Box<int> box;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('seed_meta_test');
      Hive.init(dir.path);
      box = await Hive.openBox<int>('areas');
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('chưa lưu: không có phiên bản và vùng phủ', () {
      final HiveSeedMeta m = HiveSeedMeta(box);

      expect(m.version(), isNull);
      expect(m.coverage(), isNull);
    });

    test('lưu rồi đọc lại đúng, tọa độ sai lệch dưới 1 mét', () async {
      final HiveSeedMeta m = HiveSeedMeta(box);

      await m.save(
        1793806937,
        const SeedCoverage(center: LatLng(10.85, 106.64), radiusM: 11234.4),
      );

      expect(m.version(), 1793806937);
      expect(m.coverage()!.center.latitude, closeTo(10.85, 1e-6));
      expect(m.coverage()!.center.longitude, closeTo(106.64, 1e-6));
      expect(m.coverage()!.radiusM, 11234);
    });

    test('thiếu một khóa: không có vùng phủ', () async {
      final HiveSeedMeta m = HiveSeedMeta(box);
      await m.save(1, const SeedCoverage(center: here, radiusM: 100));
      await box.delete('__seed_r');

      expect(m.coverage(), isNull);
    });

    test('không đụng tới khóa của các vùng đã tải', () async {
      final HiveSeedMeta m = HiveSeedMeta(box);
      await box.put('10.853_106.640_1000', 42);

      await m.save(1, const SeedCoverage(center: here, radiusM: 100));

      expect(box.get('10.853_106.640_1000'), 42);
    });
  });

  group('PlaceRepositoryImpl với dữ liệu tải sẵn', () {
    late FakeLocal local;
    late FakeRemote remote;
    SeedCoverage? coverage;

    PlaceRepositoryImpl build() => PlaceRepositoryImpl(
      remote,
      local,
      clock: () => DateTime.utc(2026, 11, 5),
      coverage: () => coverage,
    );

    List<String> placeIds(Either<Failure, List<PlaceDistance>> r) =>
        <String>[for (final PlaceDistance d in r.rightOrNull!) d.place.id]
          ..sort();

    setUp(() {
      local = FakeLocal()
        ..places['a'] = pm('a', 10.78, 106.70)
        ..places['far'] = pm('far', 10.90, 106.90);
      remote = FakeRemote();
      coverage = const SeedCoverage(center: here, radiusM: 10000);
    });

    test(
      'trong vùng đã tải: không gọi mạng, chỉ trả địa điểm trong bán kính',
      () async {
        final r = await build().getPlacesNear(here, 500);

        expect(placeIds(r), <String>['a']);
        expect(remote.calls, 0);
      },
    );

    test('trong vùng đã tải: làm mới cũng không gọi mạng', () async {
      await build().getPlacesNear(here, 500, forceRefresh: true);

      expect(remote.calls, 0);
    });

    test('trong vùng đã tải nhưng không có địa điểm nào: trả danh sách rỗng, không phải lỗi', () async {
      local.places.clear();

      final r = await build().getPlacesNear(here, 500);

      expect(r.isRight(), isTrue);
      expect(r.rightOrNull, isEmpty);
      expect(remote.calls, 0);
    });

    test('ngoài vùng đã tải: gọi mạng như trước, lỗi mạng và không có dữ liệu thì báo lỗi', () async {
      coverage = const SeedCoverage(center: LatLng(11.5, 107.0), radiusM: 5000);
      local.places.clear();
      remote.result = const Left<Failure, List<PlaceModel>>(
        NetworkFailure('Không kết nối được máy chủ'),
      );

      final r = await build().getPlacesNear(here, 500);

      expect(remote.calls, 1);
      expect(r.leftOrNull?.message, 'Không kết nối được máy chủ');
    });

    test('truy vấn vượt biên vùng: gọi mạng, nhưng vẫn trả dữ liệu trên máy khi mạng lỗi', () async {
      coverage = const SeedCoverage(center: here, radiusM: 1000);
      remote.result = const Left<Failure, List<PlaceModel>>(
        NetworkFailure('lỗi'),
      );

      final r = await build().getPlacesNear(
        LatLng(here.latitude + 500 / 111320.0, here.longitude),
        800,
      );

      expect(remote.calls, 1);
      expect(placeIds(r), <String>['a']);
    });

    test(
      'chưa có dữ liệu tải sẵn: hành vi cũ, lỗi mạng thì dùng dữ liệu đã có',
      () async {
        coverage = null;
        remote.result = const Left<Failure, List<PlaceModel>>(
          NetworkFailure('lỗi'),
        );

        final r = await build().getPlacesNear(here, 500);

        expect(remote.calls, 1);
        expect(placeIds(r), <String>['a']);
      },
    );

    test('chỉ đọc dữ liệu đã lưu: không bao giờ gọi mạng', () async {
      coverage = null;

      await build().getPlacesNear(here, 500, cacheOnly: true);

      expect(remote.calls, 0);
    });
  });
}
