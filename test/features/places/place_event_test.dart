import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';

PlaceSearchEvent bareSearch() => PlaceSearchEvent(
      id: 's', query: 'q', resultCount: 0, occurredAt: DateTime.utc(2026),
    );

void main() {
  group('timeSlotName', () {
    test('ranh giới các khung giờ giống máy chủ', () {
      final Map<int, String> expected = <int, String>{
        0: 'night', 4: 'night', 5: 'morning', 9: 'morning', 10: 'noon', 13: 'noon',
        14: 'afternoon', 17: 'afternoon', 18: 'evening', 21: 'evening', 22: 'night', 23: 'night',
      };
      expected.forEach((int hour, String slot) {
        expect(timeSlotName(hour), slot, reason: 'giờ $hour');
      });
    });
  });

  group('PlaceEventType', () {
    test('tên gửi lên máy chủ', () {
      expect(PlaceEventType.searchClick.wire, 'search_click');
      expect(PlaceEventType.values.map((PlaceEventType t) => t.wire).toSet(), <String>{
        'impression', 'open', 'save', 'directions', 'dismiss', 'visit', 'search_click',
      });
    });

    test('fromWire: nhận đúng, từ chối lạ', () {
      expect(PlaceEventType.fromWire('save'), PlaceEventType.save);
      expect(PlaceEventType.fromWire('hack'), isNull);
      expect(PlaceEventType.fromWire(null), isNull);
    });
  });

  group('PlaceEvent', () {
    final PlaceEvent e = PlaceEvent(
      id: 'abc',
      placeId: 'node/1',
      type: PlaceEventType.directions,
      occurredAt: DateTime.utc(2026, 11, 8, 9, 30),
      timeSlot: 'morning',
    );

    test('toJson rồi tryFromJson cho lại đúng sự kiện', () {
      expect(PlaceEvent.tryFromJson(e.toJson()), e);
    });

    test('thời gian gửi đi là UTC có chữ Z, thiếu khung giờ thì bỏ khóa', () {
      expect(e.toJson()['occurred_at'], '2026-11-08T09:30:00.000Z');
      final PlaceEvent noSlot = PlaceEvent(
        id: 'x', placeId: 'n', type: PlaceEventType.open, occurredAt: DateTime.utc(2026),
      );
      expect(noSlot.toJson().containsKey('time_slot'), isFalse);
    });

    test('thời gian giờ địa phương được đổi sang UTC khi gửi', () {
      final DateTime local = DateTime(2026, 11, 8, 9, 30);
      final PlaceEvent r = PlaceEvent(id: 'x', placeId: 'n', type: PlaceEventType.open, occurredAt: local);
      expect(DateTime.parse(r.toJson()['occurred_at']! as String).isAtSameMomentAs(local), isTrue);
    });

    test('dữ liệu hỏng trả null thay vì ném lỗi', () {
      for (final Object? bad in <Object?>[
        null, 'x', 5, <Object?>[],
        <String, Object?>{},
        <String, Object?>{'id': 'a', 'place_id': 'n', 'type': 'hack', 'occurred_at': '2026-01-01T00:00:00Z'},
        <String, Object?>{'id': 'a', 'place_id': 'n', 'type': 'open', 'occurred_at': 'không phải ngày'},
        <String, Object?>{'id': 1, 'place_id': 'n', 'type': 'open', 'occurred_at': '2026-01-01T00:00:00Z'},
      ]) {
        expect(PlaceEvent.tryFromJson(bad), isNull, reason: '$bad');
      }
    });
  });

  group('PlaceSearchEvent', () {
    final PlaceSearchEvent s = PlaceSearchEvent(
      id: 's1',
      query: 'địa điểm hẹn hò',
      resultCount: 7,
      occurredAt: DateTime.utc(2026, 11, 8),
      intent: const <String, Object?>{'categories': <String>['ca_phe'], 'mood': 'yên tĩnh'},
      clickedPlaceId: 'node/1',
    );

    test('toJson rồi tryFromJson cho lại đúng', () {
      final PlaceSearchEvent? back = PlaceSearchEvent.tryFromJson(s.toJson());
      expect(back?.query, 'địa điểm hẹn hò');
      expect(back?.resultCount, 7);
      expect(back?.clickedPlaceId, 'node/1');
      expect(back?.intent?['mood'], 'yên tĩnh');
    });

    test('khóa tùy chọn được bỏ khi không có', () {
      final Map<String, Object?> json = bareSearch().toJson();
      expect(json.containsKey('intent'), isFalse);
      expect(json.containsKey('clicked_place_id'), isFalse);
    });

    test('dữ liệu hỏng trả null', () {
      expect(PlaceSearchEvent.tryFromJson(<String, Object?>{'id': 's'}), isNull);
      expect(PlaceSearchEvent.tryFromJson('x'), isNull);
      expect(
        PlaceSearchEvent.tryFromJson(<String, Object?>{
          'id': 's', 'query': 'q', 'result_count': 'ba', 'occurred_at': '2026-01-01T00:00:00Z',
        }),
        isNull,
      );
    });
  });
}
