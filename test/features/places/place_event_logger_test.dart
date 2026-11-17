import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';
import 'package:smart_travel_journal/features/places/domain/place_event_logger.dart';

import '../../helpers/place_event_test_data.dart';

void main() {
  late MemoryEventStore store;
  late FakeSettings settings;
  late DateTime now;
  late int flushes;
  late int nextId;

  setUp(() {
    store = MemoryEventStore();
    settings = FakeSettings();
    now = DateTime(2026, 11, 8, 9, 30); // giờ địa phương: buổi sáng
    flushes = 0;
    nextId = 0;
  });

  PlaceEventLogger build({Duration delay = Duration.zero}) => PlaceEventLogger(
        store: store,
        settings: settings,
        flush: () async => flushes++,
        clock: () => now,
        newId: () => 'id${nextId++}',
        flushDelay: delay,
      );

  test('ghi sự kiện với id, khung giờ địa phương và thời gian UTC', () async {
    final PlaceEventLogger l = build();

    await l.log('node/1', PlaceEventType.save);

    final PlaceEvent e = store.events.single;
    expect((e.id, e.placeId, e.type, e.timeSlot), ('id0', 'node/1', PlaceEventType.save, 'morning'));
    expect(e.occurredAt, now.toUtc());
    l.dispose();
  });

  test('khung giờ lấy theo giờ địa phương của đồng hồ', () async {
    now = DateTime(2026, 11, 8, 19);
    final PlaceEventLogger l = build();

    await l.log('node/1', PlaceEventType.open);

    expect(store.events.single.timeSlot, 'evening');
    l.dispose();
  });

  test('lượt xem lặp lại trong thời gian chờ chỉ tính một lần, loại sự kiện khác thì không bị chặn', () async {
    final PlaceEventLogger l = build();

    await l.log('node/1', PlaceEventType.impression);
    now = now.add(const Duration(minutes: 5));
    await l.log('node/1', PlaceEventType.impression);
    await l.log('node/1', PlaceEventType.open);
    await l.log('node/2', PlaceEventType.impression);

    expect(store.events.map((PlaceEvent e) => '${e.placeId}:${e.type.wire}'),
        <String>['node/1:impression', 'node/1:open', 'node/2:impression']);
    l.dispose();
  });

  test('hết thời gian chờ thì lượt xem được tính lại', () async {
    final PlaceEventLogger l = build();

    await l.log('node/1', PlaceEventType.impression);
    now = now.add(const Duration(minutes: 11));
    await l.log('node/1', PlaceEventType.impression);

    expect(store.events, hasLength(2));
    l.dispose();
  });

  group('tìm kiếm', () {
    test('ghi câu tìm đã gọn khoảng trắng', () async {
      final PlaceEventLogger l = build();

      await l.logSearch(
        query: '  địa điểm   hẹn hò ',
        resultCount: 7,
        intent: const <String, Object?>{'mood': 'yên tĩnh'},
      );

      final PlaceSearchEvent s = store.searches.single;
      expect((s.query, s.resultCount, s.intent?['mood']), ('địa điểm hẹn hò', 7, 'yên tĩnh'));
      l.dispose();
    });

    test('câu tìm trống bị bỏ, quá dài thì cắt còn 200 ký tự, số kết quả âm thành 0', () async {
      final PlaceEventLogger l = build();

      await l.logSearch(query: '   ', resultCount: 1);
      await l.logSearch(query: 'x' * 300, resultCount: -5);

      expect(store.searches, hasLength(1));
      expect(store.searches.single.query.length, 200);
      expect(store.searches.single.resultCount, 0);
      l.dispose();
    });

    test('người dùng tắt lưu nội dung tìm kiếm: không ghi gì', () async {
      settings.upload = false;
      final PlaceEventLogger l = build();

      await l.logSearch(query: 'quán ăn ngon', resultCount: 3);

      expect(store.searches, isEmpty);
      expect(flushes, 0);
      l.dispose();
    });

    test('tắt lưu nội dung tìm kiếm không ảnh hưởng sự kiện địa điểm', () async {
      settings.upload = false;
      final PlaceEventLogger l = build();

      await l.log('node/1', PlaceEventType.open);

      expect(store.events, hasLength(1));
      l.dispose();
    });
  });

  group('gửi lên máy chủ', () {
    test('nhiều lần ghi liên tiếp chỉ gây một lần gửi', () async {
      final PlaceEventLogger l = build();

      await l.log('node/1', PlaceEventType.open);
      await l.log('node/2', PlaceEventType.save);
      await l.logSearch(query: 'cà phê', resultCount: 2);
      await pumpEventQueue();

      expect(flushes, 1);
      l.dispose();
    });

    test('flushNow gửi ngay và hủy lần gửi đang chờ', () async {
      final PlaceEventLogger l = build(delay: const Duration(seconds: 30));
      await l.log('node/1', PlaceEventType.open);

      await l.flushNow();

      expect(flushes, 1);
      l.dispose();
    });

    test('dispose hủy lần gửi đang chờ', () async {
      final PlaceEventLogger l = build();
      await l.log('node/1', PlaceEventType.open);

      l.dispose();
      await pumpEventQueue();

      expect(flushes, 0);
    });
  });
}
