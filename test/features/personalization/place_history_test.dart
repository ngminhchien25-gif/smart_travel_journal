import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/personalization/domain/history_weights.dart';
import 'package:smart_travel_journal/features/personalization/domain/place_history.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';

import '../../helpers/personalization_test_data.dart';

final DateTime t0 = DateTime.utc(2026, 11, 1, 3);
final DateTime t30 = t0.add(const Duration(days: 30));

PlaceHistoryEntry fresh() => PlaceHistoryEntry.empty('node/1', t0);

void main() {
  group('trọng số và phân rã', () {
    test('trọng số đúng như thiết kế', () {
      expect(kEventWeights, <PlaceEventType, double>{
        PlaceEventType.impression: 0.1,
        PlaceEventType.open: 1,
        PlaceEventType.searchClick: 2,
        PlaceEventType.directions: 3,
        PlaceEventType.save: 4,
        PlaceEventType.visit: 5,
        PlaceEventType.dismiss: -2,
      });
    });

    test('bán rã 30 ngày: 0 ngày là 1, 30 ngày là 0,5, 60 ngày là 0,25', () {
      expect(decayFactor(Duration.zero), 1.0);
      expect(decayFactor(const Duration(days: 30)), closeTo(0.5, 1e-12));
      expect(decayFactor(const Duration(days: 60)), closeTo(0.25, 1e-12));
    });

    test('thời điểm ở tương lai không làm tăng điểm', () {
      expect(decayFactor(const Duration(days: -5)), 1.0);
    });
  });

  group('PlaceHistoryEntry', () {
    test('một lượt mở: 1 điểm, sau 30 ngày còn 0,5', () {
      final PlaceHistoryEntry e = fresh().applied(historyEvent('node/1', PlaceEventType.open, t0));

      expect(e.positive(t0), closeTo(1.0, 1e-12));
      expect(e.positive(t30), closeTo(0.5, 1e-12));
    });

    test('cộng dồn các loại sự kiện: lưu 4 + chỉ đường 3', () {
      final PlaceHistoryEntry e = fresh()
          .applied(historyEvent('node/1', PlaceEventType.save, t0))
          .applied(historyEvent('node/1', PlaceEventType.directions, t0));

      expect(e.score(t0), closeTo(7.0, 1e-12));
      expect(e.events, 2);
    });

    test('dismiss trừ điểm nhưng điểm không xuống dưới 0', () {
      final PlaceHistoryEntry e = fresh()
          .applied(historyEvent('node/1', PlaceEventType.open, t0))
          .applied(historyEvent('node/1', PlaceEventType.dismiss, t0));

      expect(e.positive(t0), closeTo(1.0, 1e-12));
      expect(e.negative(t0), closeTo(-2.0, 1e-12));
      expect(e.score(t0), 0.0);
    });

    test('phân rã từng sự kiện theo tuổi của nó: lượt ghé cũ 30 ngày + lượt mở mới', () {
      final PlaceHistoryEntry e = fresh()
          .applied(historyEvent('node/1', PlaceEventType.visit, t0))
          .applied(historyEvent('node/1', PlaceEventType.open, t30));

      expect(e.score(t30), closeTo(5 * 0.5 + 1, 1e-9));
      expect(e.score(t30.add(const Duration(days: 30))), closeTo((5 * 0.5 + 1) * 0.5, 1e-9));
    });

    test('sự kiện đến sai thứ tự cho cùng kết quả', () {
      final PlaceHistoryEntry inOrder = fresh()
          .applied(historyEvent('node/1', PlaceEventType.visit, t0))
          .applied(historyEvent('node/1', PlaceEventType.open, t30));
      final PlaceHistoryEntry reversed = PlaceHistoryEntry.empty('node/1', t30)
          .applied(historyEvent('node/1', PlaceEventType.open, t30))
          .applied(historyEvent('node/1', PlaceEventType.visit, t0));

      expect(reversed.score(t30), closeTo(inOrder.score(t30), 1e-9));
    });

    test('khung giờ chỉ cộng trọng số dương; dismiss không vào khung giờ', () {
      final PlaceHistoryEntry e = fresh()
          .applied(historyEvent('node/1', PlaceEventType.save, t0, slot: 'morning'))
          .applied(historyEvent('node/1', PlaceEventType.open, t0, slot: 'noon'))
          .applied(historyEvent('node/1', PlaceEventType.dismiss, t0, slot: 'night'));

      expect(e.slotWeight('morning', t0), closeTo(4.0, 1e-12));
      expect(e.slotWeight('noon', t0), closeTo(1.0, 1e-12));
      expect(e.slotWeight('night', t0), 0.0);
    });

    test('thiếu khung giờ thì tính từ giờ địa phương của sự kiện', () {
      final PlaceHistoryEntry e = fresh().applied(
        historyEvent('node/1', PlaceEventType.open, t0, slot: null),
      );

      final String expected = timeSlotName(t0.toLocal().hour);
      expect(e.slotWeight(expected, t0), closeTo(1.0, 1e-12));
    });

    test('đếm lượt ghé thật, không phân rã', () {
      final PlaceHistoryEntry e = fresh()
          .applied(historyEvent('node/1', PlaceEventType.visit, t0))
          .applied(historyEvent('node/1', PlaceEventType.visit, t30))
          .applied(historyEvent('node/1', PlaceEventType.open, t30));

      expect(e.visits, 2);
      expect(e.events, 3);
    });

    test('nhóm đã biết được giữ lại khi sự kiện sau không nêu nhóm', () {
      final PlaceHistoryEntry e = fresh()
          .applied(historyEvent('node/1', PlaceEventType.open, t0), category: NoteCategory.cafe)
          .applied(historyEvent('node/1', PlaceEventType.open, t0));

      expect(e.category, NoteCategory.cafe);
    });

    test('JSON: ghi rồi đọc lại giữ nguyên', () {
      final PlaceHistoryEntry e = fresh()
          .applied(historyEvent('node/1', PlaceEventType.save, t0, slot: 'evening'), category: NoteCategory.food)
          .applied(historyEvent('node/1', PlaceEventType.visit, t30), category: NoteCategory.food);

      final PlaceHistoryEntry? back = PlaceHistoryEntry.tryFromJson(e.toJson());

      expect(back, isNotNull);
      expect(back!.toJson(), e.toJson());
      expect(back.score(t30), closeTo(e.score(t30), 1e-12));
    });

    test('dữ liệu hỏng thì trả null, không ném lỗi', () {
      expect(PlaceHistoryEntry.tryFromJson('x'), isNull);
      expect(PlaceHistoryEntry.tryFromJson(<String, Object?>{}), isNull);
      expect(
        PlaceHistoryEntry.tryFromJson(<String, Object?>{
          'id': 'a', 'last': 1, 'c': <String, Object?>{'open': 'x'}, 's': <String, Object?>{},
        }),
        isNull,
      );
      expect(
        PlaceHistoryEntry.tryFromJson(<String, Object?>{
          'id': 'a', 'last': 1, 'c': <String, Object?>{'open': -1}, 's': <String, Object?>{},
        }),
        isNull,
      );
      expect(
        PlaceHistoryEntry.tryFromJson(<String, Object?>{'id': 'a', 'last': 'sai', 'c': <String, Object?>{}, 's': <String, Object?>{}}),
        isNull,
      );
    });
  });
}
