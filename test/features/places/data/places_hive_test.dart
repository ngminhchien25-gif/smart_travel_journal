import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/data/datasources/place_local_data_source.dart';
import 'package:smart_travel_journal/features/places/data/models/place_model.dart';
import 'package:smart_travel_journal/features/places/data/places_boxes.dart';
import 'package:smart_travel_journal/features/places/data/repositories/ai_suggestion_cache_impl.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

PlaceModel model(String id, {String name = 'A'}) => PlaceModel(
      id: id,
      name: name,
      categoryId: 'ca_phe',
      latitude: 10.7769,
      longitude: 106.7009,
      fetchedAtMs: 1000,
    );

void main() {
  late Directory dir;
  late Box<PlaceModel> placesBox;
  late Box<int> areasBox;
  late Box<String> aiBox;
  late PlaceLocalDataSourceImpl local;
  late AiSuggestionCacheImpl cache;

  setUpAll(() => Hive.registerAdapter(PlaceModelAdapter()));

  Future<void> openAll() async {
    placesBox = await Hive.openBox<PlaceModel>(PlacesBoxes.places);
    areasBox = await Hive.openBox<int>(PlacesBoxes.areas);
    aiBox = await Hive.openBox<String>(PlacesBoxes.aiSuggestions);
    local = PlaceLocalDataSourceImpl(placesBox: placesBox, areasBox: areasBox);
    cache = AiSuggestionCacheImpl(aiBox);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('places_hive_test');
    Hive.init(dir.path);
    await openAll();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  group('PlaceModel', () {
    test('entity -> model -> entity giữ nguyên', () {
      final Place p = Place(
        id: 'node/1',
        name: 'Cà phê A',
        category: NoteCategory.cafe,
        position: const LatLng(10.7769, 106.7009),
        fetchedAt: DateTime.utc(2026, 10, 11),
      );
      expect(PlaceModel.fromEntity(p).toEntity(), p);
    });

    test('mã danh mục lạ rơi về "khác"', () {
      final PlaceModel m = PlaceModel(
        id: 'x', name: 'x', categoryId: 'moi',
        latitude: 0, longitude: 0, fetchedAtMs: 0,
      );
      expect(m.toEntity().category, NoteCategory.other);
    });
  });

  group('PlaceLocalDataSource', () {
    test('upsertAll ghi đè theo id, không tạo bản trùng', () async {
      await local.upsertAll(<PlaceModel>[model('a', name: 'Cũ')]);
      await local.upsertAll(<PlaceModel>[model('a', name: 'Mới'), model('b')]);

      expect(local.all(), hasLength(2));
      expect(placesBox.get('a')!.name, 'Mới');
    });

    test('dữ liệu còn nguyên sau khi đóng và mở lại hộp', () async {
      await local.upsertAll(<PlaceModel>[model('a')]);
      await local.markAreaFetched('khu-1', 555);
      await placesBox.close();
      await areasBox.close();

      await openAll();
      expect(local.all().single.id, 'a');
      expect(local.areaFetchedAtMs('khu-1'), 555);
    });

    test('vùng chưa tải: null', () {
      expect(local.areaFetchedAtMs('chua-co'), isNull);
    });
  });

  group('AiSuggestionCacheImpl', () {
    const List<AiPick> picks = <AiPick>[
      AiPick(placeId: 'node/1', score: 0.8, reason: 'Gần, hợp buổi sáng'),
      AiPick(placeId: 'node/2', score: 0.5, reason: 'Hợp sở thích'),
    ];
    final DateTime at = DateTime.utc(2026, 10, 11, 1);

    test('ghi rồi đọc lại đúng nội dung, kể cả sau khi đóng và mở hộp', () async {
      unwrap(await cache.write('k', at, picks));
      await aiBox.close();
      await openAll();

      final CachedPicks? r = unwrap(await cache.read('k'));
      expect(r!.generatedAt, at);
      expect(r.picks, picks);
    });

    test('khóa chưa có: Right(null)', () async {
      expect(unwrap(await cache.read('khong-co')), isNull);
    });

    test('bản lưu hỏng được coi là chưa có, không báo lỗi', () async {
      await aiBox.put('hong', '{không phải json');
      await aiBox.put('sai-kieu', '{"generatedAtMs":"x","picks":5}');

      expect(unwrap(await cache.read('hong')), isNull);
      expect(unwrap(await cache.read('sai-kieu')), isNull);
    });

    test('ghi cùng khóa thì thay bản cũ', () async {
      unwrap(await cache.write('k', at, picks));
      unwrap(await cache.write('k', at, <AiPick>[picks.first]));

      expect(unwrap(await cache.read('k'))!.picks, hasLength(1));
      expect(aiBox.length, 1);
    });

    test('vượt 50 mục: xóa các mục cũ nhất', () async {
      for (int i = 0; i < 52; i++) {
        unwrap(await cache.write('k$i', at.add(Duration(minutes: i)), picks));
      }

      expect(aiBox.length, AiSuggestionCacheImpl.maxEntries);
      expect(aiBox.containsKey('k0'), isFalse);
      expect(aiBox.containsKey('k1'), isFalse);
      expect(aiBox.containsKey('k51'), isTrue);
    });
  });
}