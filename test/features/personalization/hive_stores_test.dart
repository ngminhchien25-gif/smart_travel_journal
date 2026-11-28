import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/personalization/data/hive_place_history_store.dart';
import 'package:smart_travel_journal/features/personalization/data/hive_visit_day_store.dart';
import 'package:smart_travel_journal/features/personalization/domain/place_history.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';

import '../../helpers/personalization_test_data.dart';

final DateTime t0 = DateTime.utc(2026, 11, 1, 3);

void main() {
  late Directory dir;
  late Box<String> box;
  late Box<String> visitBox;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('personalization_store_test');
    Hive.init(dir.path);
    box = await Hive.openBox<String>('place_history');
    visitBox = await Hive.openBox<String>('place_visit_days');
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  HivePlaceHistoryStore build({int maxEntries = 5000}) =>
      HivePlaceHistoryStore(box, maxEntries: maxEntries, clock: () => t0);

  group('HivePlaceHistoryStore', () {
    test('mỗi địa điểm một mục, các sự kiện cộng dồn vào đó', () async {
      final HivePlaceHistoryStore s = build();

      await s.record(historyEvent('node/1', PlaceEventType.open, t0));
      await s.record(historyEvent('node/1', PlaceEventType.save, t0));

      final List<PlaceHistoryEntry> all = s.all();
      expect(all, hasLength(1));
      expect(all.single.placeId, 'node/1');
      expect(all.single.score(t0), closeTo(5.0, 1e-9));
      expect(all.single.events, 2);
    });

    test('nhóm được lưu cùng mục', () async {
      final HivePlaceHistoryStore s = build();

      await s.record(historyEvent('node/1', PlaceEventType.open, t0), category: NoteCategory.cafe);

      expect(s.all().single.category, NoteCategory.cafe);
    });

    test('đọc lại sau khi mở lại hộp vẫn còn (dữ liệu thật trên đĩa)', () async {
      await build().record(historyEvent('node/1', PlaceEventType.visit, t0));
      await box.close();
      box = await Hive.openBox<String>('place_history');

      expect(build().all().single.visits, 1);
    });

    test('vượt giới hạn thì bỏ địa điểm có điểm thấp nhất', () async {
      final HivePlaceHistoryStore s = build(maxEntries: 2);

      await s.record(historyEvent('a', PlaceEventType.visit, t0));
      await s.record(historyEvent('b', PlaceEventType.open, t0));
      await s.record(historyEvent('c', PlaceEventType.save, t0));

      final Set<String> ids = <String>{for (final PlaceHistoryEntry e in s.all()) e.placeId};
      expect(ids, <String>{'a', 'c'});
    });

    test('mục hỏng bị bỏ trước khi bỏ mục tốt', () async {
      final HivePlaceHistoryStore s = build(maxEntries: 3);
      await box.put('hong', '{khong phai json');

      await s.record(historyEvent('a', PlaceEventType.open, t0));
      await s.record(historyEvent('b', PlaceEventType.open, t0));
      await s.record(historyEvent('c', PlaceEventType.open, t0));

      expect(box.containsKey('hong'), isFalse);
      expect(s.all(), hasLength(3));
    });

    test('all() bỏ qua mục hỏng, không ném lỗi', () async {
      final HivePlaceHistoryStore s = build();
      await s.record(historyEvent('a', PlaceEventType.open, t0));
      await box.put('hong1', '{khong phai json');
      await box.put('hong2', '{"id":"x"}');

      expect(s.all().map((PlaceHistoryEntry e) => e.placeId), <String>['a']);
    });

    test('purgeCorrupt xóa mục hỏng và trả về số đã xóa', () async {
      final HivePlaceHistoryStore s = build();
      await s.record(historyEvent('a', PlaceEventType.open, t0));
      await box.put('hong1', '{khong phai json');
      await box.put('hong2', '{"id":"x"}');

      expect(await s.purgeCorrupt(), 2);
      expect(box.keys.toList(), <Object?>['a']);
      expect(await s.purgeCorrupt(), 0);
    });

    test('ghi đè mục hỏng của chính địa điểm đó bằng mục mới', () async {
      final HivePlaceHistoryStore s = build();
      await box.put('a', '{khong phai json');

      await s.record(historyEvent('a', PlaceEventType.open, t0));

      expect(s.all().single.events, 1);
    });

    test('clear xóa sạch', () async {
      final HivePlaceHistoryStore s = build();
      await s.record(historyEvent('a', PlaceEventType.open, t0));

      await s.clear();

      expect(s.all(), isEmpty);
    });

    test('mã địa điểm không hợp lệ cho Hive bị bỏ qua, không ném lỗi', () async {
      final HivePlaceHistoryStore s = build();

      await s.record(historyEvent('địa điểm', PlaceEventType.open, t0));
      await s.record(historyEvent('x' * 300, PlaceEventType.open, t0));

      expect(s.all(), isEmpty);
    });
  });

  group('HiveVisitDayStore', () {
    test('nhớ khóa đã thêm', () async {
      final HiveVisitDayStore s = HiveVisitDayStore(visitBox);

      expect(s.has('a|2026-11-01'), isFalse);
      await s.add('a|2026-11-01');

      expect(s.has('a|2026-11-01'), isTrue);
      expect(s.clearedAt, isNull);
    });

    test('clear xóa khóa và ghi mốc xóa', () async {
      final HiveVisitDayStore s = HiveVisitDayStore(visitBox);
      await s.add('a|2026-11-01');

      await s.clear(t0);

      expect(s.has('a|2026-11-01'), isFalse);
      expect(s.clearedAt, t0);
    });
  });
}
