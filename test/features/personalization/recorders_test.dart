import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/personalization/data/place_category_lookup.dart';
import 'package:smart_travel_journal/features/personalization/domain/history_recorder.dart';
import 'package:smart_travel_journal/features/personalization/domain/preference_model.dart';
import 'package:smart_travel_journal/features/personalization/domain/profile_service.dart';
import 'package:smart_travel_journal/features/personalization/domain/visit_recorder.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';

import '../../helpers/personalization_test_data.dart';

final DateTime t0 = DateTime.utc(2026, 11, 1, 3);

void main() {
  group('PlaceHistoryRecorder', () {
    test('cộng sự kiện vào lịch sử kèm nhóm tra được', () async {
      final InMemoryHistoryStore store = InMemoryHistoryStore();
      final PlaceHistoryRecorder r = PlaceHistoryRecorder(
        store: store,
        categoryOf: (String id) => id == 'node/1' ? NoteCategory.cafe : null,
      );

      r.onEvent(historyEvent('node/1', PlaceEventType.save, t0));
      await pumpEventQueue();

      expect(store.entries['node/1']!.category, NoteCategory.cafe);
      expect(store.entries['node/1']!.score(t0), closeTo(4.0, 1e-9));
    });

    test('kho lỗi thì nuốt lỗi, không ném ra ngoài', () async {
      final InMemoryHistoryStore store = InMemoryHistoryStore()
        ..failOnRecord = true;
      final PlaceHistoryRecorder r = PlaceHistoryRecorder(store: store);

      r.onEvent(historyEvent('node/1', PlaceEventType.open, t0));
      await r.record(historyEvent('node/1', PlaceEventType.open, t0));
      await pumpEventQueue();

      expect(store.entries, isEmpty);
    });

    test('tra nhóm lỗi thì vẫn ghi (nhóm không rõ)', () async {
      final InMemoryHistoryStore store = InMemoryHistoryStore();
      final PlaceHistoryRecorder r = PlaceHistoryRecorder(
        store: store,
        categoryOf: (String id) => null,
      );

      await r.record(historyEvent('node/9', PlaceEventType.open, t0));

      expect(store.entries['node/9']!.category, isNull);
    });
  });

  group('VisitRecorder', () {
    late InMemoryVisitDays days;
    late List<(String, DateTime)> logged;
    late VisitRecorder recorder;

    setUp(() {
      days = InMemoryVisitDays();
      logged = <(String, DateTime)>[];
      recorder = VisitRecorder(
        days: days,
        log: (String id, DateTime at) async => logged.add((id, at)),
      );
    });

    final DateTime start = DateTime(2026, 11, 5, 12, 0);

    test('dayKey theo ngày địa phương', () {
      expect(
        VisitRecorder.dayKey('node/1', DateTime(2026, 11, 5, 23, 30)),
        'node/1|2026-11-05',
      );
      expect(
        VisitRecorder.dayKey('node/1', DateTime(2026, 1, 2, 0, 5)),
        'node/1|2026-01-02',
      );
    });

    test('ghi một lượt ghé với đúng thời điểm của điểm dừng', () async {
      final bool ok = await recorder.recordStay(
        placeId: 'node/1',
        startedAt: start,
        stayed: const Duration(minutes: 25),
      );

      expect(ok, isTrue);
      expect(logged, <(String, DateTime)>[('node/1', start)]);
    });

    test('tối đa một lần cho mỗi (địa điểm, ngày)', () async {
      await recorder.recordStay(
        placeId: 'node/1',
        startedAt: start,
        stayed: const Duration(minutes: 30),
      );
      final bool again = await recorder.recordStay(
        placeId: 'node/1',
        startedAt: start.add(const Duration(hours: 3)),
        stayed: const Duration(minutes: 30),
      );

      expect(again, isFalse);
      expect(logged, hasLength(1));
    });

    test('hôm sau hoặc nơi khác thì ghi tiếp', () async {
      await recorder.recordStay(
        placeId: 'node/1',
        startedAt: start,
        stayed: const Duration(minutes: 30),
      );
      await recorder.recordStay(
        placeId: 'node/1',
        startedAt: start.add(const Duration(days: 1)),
        stayed: const Duration(minutes: 30),
      );
      await recorder.recordStay(
        placeId: 'node/2',
        startedAt: start,
        stayed: const Duration(minutes: 30),
      );

      expect(logged, hasLength(3));
    });

    test('dừng ngắn hơn 10 phút không tính là ghé', () async {
      final bool ok = await recorder.recordStay(
        placeId: 'node/1',
        startedAt: start,
        stayed: const Duration(minutes: 9, seconds: 59),
      );

      expect(ok, isFalse);
      expect(logged, isEmpty);
    });

    test('điểm dừng trước lần xóa lịch sử không được ghi lại', () async {
      days.cleared = start.add(const Duration(days: 1));

      final bool old = await recorder.recordStay(
        placeId: 'node/1',
        startedAt: start,
        stayed: const Duration(minutes: 30),
      );
      final bool fresh = await recorder.recordStay(
        placeId: 'node/1',
        startedAt: start.add(const Duration(days: 2)),
        stayed: const Duration(minutes: 30),
      );

      expect(old, isFalse);
      expect(fresh, isTrue);
    });

    test('mã địa điểm Hive không nhận được thì bỏ qua', () async {
      final bool ok = await recorder.recordStay(
        placeId: 'địa điểm',
        startedAt: start,
        stayed: const Duration(minutes: 30),
      );

      expect(ok, isFalse);
      expect(logged, isEmpty);
    });

    test('bộ ghi sự kiện lỗi thì không ném lỗi', () async {
      final VisitRecorder broken = VisitRecorder(
        days: days,
        log: (String id, DateTime at) async => throw StateError('hỏng'),
      );

      final bool ok = await broken.recordStay(
        placeId: 'node/1',
        startedAt: start,
        stayed: const Duration(minutes: 30),
      );

      expect(ok, isFalse);
    });
  });

  group('PlaceCategoryLookup', () {
    test('tra theo mã, dựng bảng một lần', () {
      int builds = 0;
      final PlaceCategoryLookup l = PlaceCategoryLookup(
        places: () {
          builds++;
          return <Place>[testPlace('a', 'A', 10, c: NoteCategory.cafe)];
        },
        clock: () => t0,
      );

      expect(l('a'), NoteCategory.cafe);
      expect(l('a'), NoteCategory.cafe);
      expect(builds, 1);
    });

    test('mã lạ: dựng lại nhưng không quá một lần mỗi khoảng chờ', () {
      DateTime now = t0;
      int builds = 0;
      bool loaded = false;
      final PlaceCategoryLookup l = PlaceCategoryLookup(
        places: () {
          builds++;
          return <Place>[
            testPlace('a', 'A', 10),
            if (loaded) testPlace('moi', 'Mới', 20, c: NoteCategory.lodging),
          ];
        },
        clock: () => now,
      );

      expect(l('a'), NoteCategory.food);
      loaded = true;
      expect(l('moi'), isNull); // vừa dựng xong, chưa đến lúc dựng lại
      expect(builds, 1);

      now = t0.add(const Duration(minutes: 2));
      expect(l('moi'), NoteCategory.lodging);
      expect(builds, 2);
    });

    test('nguồn địa điểm lỗi thì trả null', () {
      final PlaceCategoryLookup l = PlaceCategoryLookup(
        places: () => throw StateError('hỏng'),
      );

      expect(l('a'), isNull);
    });
  });

  group('ProfileService', () {
    test('dựng hồ sơ từ ghi chú và lịch sử', () {
      final InMemoryHistoryStore store = InMemoryHistoryStore();
      store.entries['f1'] = historyOf('f1', NoteCategory.food, <PlaceEventType>[
        PlaceEventType.visit,
      ], t0);
      final ProfileService s = ProfileService(store: store, clock: () => t0);
      final Note note = Note(
        id: 'n1',
        title: 'Cà phê',
        category: NoteCategory.cafe,
        position: away(0),
        createdAt: t0,
        updatedAt: t0,
        rating: 5,
      );

      final PreferenceModel p = s.build(<Note>[note]);

      expect(p.categoryPreference(NoteCategory.cafe), closeTo(0.6, 1e-9));
      expect(p.categoryPreference(NoteCategory.food), closeTo(0.4, 1e-9));
      expect(p.placeAffinity('f1'), 1.0);
    });

    test('đọc lịch sử lỗi thì trả hồ sơ rỗng (xếp hạng như cũ)', () {
      final InMemoryHistoryStore store = InMemoryHistoryStore()
        ..failOnRead = true;

      final PreferenceModel p = ProfileService(store: store)
          .build(const <Note>[]);

      expect(p.isEmpty, isTrue);
    });
  });
}
