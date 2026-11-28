import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/places/data/place_event_uploader.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';
import 'package:smart_travel_journal/features/places/domain/place_event_logger.dart';

import '../../helpers/place_event_test_data.dart';

void main() {
  group('PlaceEventLogger.onLogged', () {
    late MemoryEventStore store;
    late PlaceEventLogger logger;

    setUp(() {
      store = MemoryEventStore();
      logger = PlaceEventLogger(
        store: store,
        settings: FakeSettings(),
        flush: () async {},
        clock: () => DateTime(2026, 11, 24, 9, 30),
        flushDelay: const Duration(hours: 1),
      );
    });

    tearDown(() => logger.dispose());

    test('được gọi sau khi sự kiện đã vào hàng đợi, với đúng sự kiện đó', () async {
      final List<PlaceEvent> seen = <PlaceEvent>[];
      logger.onLogged = (PlaceEvent e) {
        expect(store.events, contains(e)); // đã vào hàng đợi trước khi gọi
        seen.add(e);
      };

      await logger.log('node/1', PlaceEventType.save);

      expect(seen.single.placeId, 'node/1');
      expect(seen.single.type, PlaceEventType.save);
      expect(seen.single.timeSlot, 'morning');
    });

    test('lỗi trong onLogged không làm hỏng việc ghi', () async {
      logger.onLogged = (PlaceEvent e) => throw StateError('hỏng');

      await logger.log('node/1', PlaceEventType.open);

      expect(store.events, hasLength(1));
    });

    test('lượt xem bị chặn bởi thời gian chờ thì không gọi onLogged', () async {
      int calls = 0;
      logger.onLogged = (PlaceEvent e) => calls++;

      await logger.log('node/1', PlaceEventType.impression);
      await logger.log('node/1', PlaceEventType.impression);

      expect(calls, 1);
      expect(store.events, hasLength(1));
    });

    test('không gán onLogged: chạy như cũ', () async {
      await logger.log('node/1', PlaceEventType.open);

      expect(store.events, hasLength(1));
    });

    test('tham số at: sự kiện mang thời điểm thật (lượt ghé suy ra từ điểm dừng cũ)', () async {
      final DateTime stay = DateTime.utc(2026, 11, 1, 3);

      await logger.log('node/2', PlaceEventType.visit, at: stay);

      final PlaceEvent e = store.events.single;
      expect(e.occurredAt, stay);
      expect(e.timeSlot, timeSlotName(stay.toLocal().hour));
    });
  });

  group('PlaceEventUploader.onCleared', () {
    test('gọi khi xóa lịch sử, sau khi hàng đợi trên máy đã xóa, và vẫn xóa trên máy chủ', () async {
      final MemoryEventStore store = MemoryEventStore();
      await store.addEvent(testEvent('e1'));
      final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{'deleted': 0}));
      bool queueEmptyWhenCalled = false;
      final PlaceEventUploader uploader = PlaceEventUploader(
        dio: api.dio,
        store: store,
        onCleared: () async => queueEmptyWhenCalled = store.events.isEmpty,
      );

      final result = await uploader.clearHistory();

      expect(result.isRight(), isTrue);
      expect(queueEmptyWhenCalled, isTrue);
      expect(api.to('/places/history'), hasLength(1));
    });

    test('onCleared lỗi thì vẫn xóa trên máy chủ', () async {
      final MemoryEventStore store = MemoryEventStore();
      final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{'deleted': 0}));
      final PlaceEventUploader uploader = PlaceEventUploader(
        dio: api.dio,
        store: store,
        onCleared: () async => throw StateError('hỏng'),
      );

      final result = await uploader.clearHistory();

      expect(result.isRight(), isTrue);
      expect(api.to('/places/history'), hasLength(1));
    });

    test('gán onCleared sau khi tạo cũng được', () async {
      final MemoryEventStore store = MemoryEventStore();
      final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{'deleted': 0}));
      final PlaceEventUploader uploader = PlaceEventUploader(dio: api.dio, store: store);
      int calls = 0;
      uploader.onCleared = () async => calls++;

      await uploader.clearHistory();

      expect(calls, 1);
    });
  });
}
