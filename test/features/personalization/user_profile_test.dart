import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/personalization/domain/place_history.dart';
import 'package:smart_travel_journal/features/personalization/domain/user_profile.dart';
import 'package:smart_travel_journal/features/places/domain/entities/note_signal.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';

import '../../helpers/personalization_test_data.dart';

final DateTime now = DateTime.utc(2026, 11, 20, 3);

UserProfile build({
  List<NoteSignal> notes = const <NoteSignal>[],
  List<PlaceHistoryEntry> history = const <PlaceHistoryEntry>[],
  DateTime? at,
}) =>
    UserProfile.build(notes: notes, history: history, now: at ?? now);

void main() {
  group('hồ sơ rỗng', () {
    test('trung tính 0,5 cho mọi nhóm, không có gần gũi', () {
      final UserProfile p = build();

      expect(p.isEmpty, isTrue);
      for (final NoteCategory c in NoteCategory.values) {
        expect(p.categoryPreference(c), 0.5);
      }
      expect(p.placeAffinity('node/1'), 0.0);
      expect(p.slotAffinity(NoteCategory.cafe, 'morning'), 0.0);
      expect(p.visitCount('node/1'), 0);
    });

    test('UserProfile.empty giống hồ sơ dựng từ không có gì', () {
      expect(UserProfile.empty.isEmpty, isTrue);
      expect(UserProfile.empty.categoryPreference(NoteCategory.food), 0.5);
    });
  });

  group('sở thích nhóm', () {
    test('chỉ có ghi chú: y hệt cách tính cũ (so với nhóm nhiều nhất, theo điểm chấm)', () {
      final UserProfile p = build(notes: <NoteSignal>[
        testNote(NoteCategory.cafe, rating: 5),
        testNote(NoteCategory.cafe, rating: 5),
        testNote(NoteCategory.food, rating: 1),
      ]);

      expect(p.isEmpty, isFalse);
      expect(p.categoryPreference(NoteCategory.cafe), 1.0);
      expect(p.categoryPreference(NoteCategory.food), closeTo(0.1, 1e-9));
      expect(p.categoryPreference(NoteCategory.sightseeing), 0.0);
    });

    test('ghi chú chưa chấm tính là 3; ghi chú đã xóa bị bỏ qua', () {
      final UserProfile p = build(notes: <NoteSignal>[
        testNote(NoteCategory.cafe),
        testNote(NoteCategory.food, rating: 5, deleted: true),
      ]);

      expect(p.categoryPreference(NoteCategory.cafe), 1.0);
      expect(p.categoryPreference(NoteCategory.food), 0.0);
    });

    test('chỉ có lịch sử: so với nhóm có nhiều trọng số nhất', () {
      final UserProfile p = build(history: <PlaceHistoryEntry>[
        historyOf('c1', NoteCategory.cafe, <PlaceEventType>[PlaceEventType.save], now),
        historyOf('f1', NoteCategory.food, <PlaceEventType>[PlaceEventType.open], now),
      ]);

      expect(p.categoryPreference(NoteCategory.cafe), 1.0);
      expect(p.categoryPreference(NoteCategory.food), closeTo(0.25, 1e-9));
    });

    test('có cả hai nguồn: 0,6 x ghi chú + 0,4 x lịch sử', () {
      final UserProfile p = build(
        notes: <NoteSignal>[testNote(NoteCategory.cafe, rating: 4)],
        history: <PlaceHistoryEntry>[
          historyOf('f1', NoteCategory.food, <PlaceEventType>[PlaceEventType.visit], now),
        ],
      );

      expect(p.categoryPreference(NoteCategory.cafe), closeTo(0.6, 1e-9));
      expect(p.categoryPreference(NoteCategory.food), closeTo(0.4, 1e-9));
    });

    test('dismiss trừ điểm: một nơi bị bỏ qua nhiều hơn được quan tâm thì không đóng góp', () {
      final UserProfile p = build(history: <PlaceHistoryEntry>[
        historyOf('c1', NoteCategory.cafe, <PlaceEventType>[
          PlaceEventType.open,
          PlaceEventType.dismiss,
          PlaceEventType.dismiss,
        ], now),
      ]);

      expect(p.isEmpty, isTrue);
      expect(p.placeAffinity('c1'), 0.0);
    });

    test('lịch sử cũ nhẹ hơn lịch sử mới (phân rã)', () {
      final DateTime old = now.subtract(const Duration(days: 60));
      final UserProfile p = build(history: <PlaceHistoryEntry>[
        historyOf('c1', NoteCategory.cafe, <PlaceEventType>[PlaceEventType.visit], old),
        historyOf('f1', NoteCategory.food, <PlaceEventType>[PlaceEventType.visit], now),
      ]);

      // cafe: 5 x 0,25 = 1,25; food: 5
      expect(p.categoryPreference(NoteCategory.food), 1.0);
      expect(p.categoryPreference(NoteCategory.cafe), closeTo(0.25, 1e-9));
    });

    test('lịch sử không biết nhóm vẫn tạo gần gũi nhưng không đổi sở thích nhóm', () {
      final PlaceHistoryEntry noCategory = PlaceHistoryEntry.empty('x', now).applied(
        historyEvent('x', PlaceEventType.open, now),
      );
      final UserProfile p = build(history: <PlaceHistoryEntry>[noCategory]);

      expect(p.isEmpty, isFalse);
      expect(p.placeAffinity('x'), 1.0);
      expect(p.categoryPreference(NoteCategory.cafe), 0.5);
      expect(p.categoryLevels, isEmpty);
    });

    test('categoryLevels chỉ gồm nhóm có dữ liệu', () {
      final UserProfile p = build(history: <PlaceHistoryEntry>[
        historyOf('c1', NoteCategory.cafe, <PlaceEventType>[PlaceEventType.save], now),
      ]);

      expect(p.categoryLevels, <NoteCategory, double>{NoteCategory.cafe: 1.0});
    });
  });

  group('gần gũi địa điểm, khung giờ, lượt ghé', () {
    test('placeAffinity chuẩn hóa theo nơi nhiều nhất; chưa tương tác là 0', () {
      final UserProfile p = build(history: <PlaceHistoryEntry>[
        historyOf('a', NoteCategory.food, <PlaceEventType>[PlaceEventType.visit], now),
        historyOf('b', NoteCategory.food, <PlaceEventType>[PlaceEventType.open], now),
      ]);

      expect(p.placeAffinity('a'), 1.0);
      expect(p.placeAffinity('b'), closeTo(0.2, 1e-9));
      expect(p.placeAffinity('chua-bao-gio'), 0.0);
    });

    test('slotAffinity: khung giờ nhóm này hay được dùng nhất là 1', () {
      final UserProfile p = build(history: <PlaceHistoryEntry>[
        historyOf('c1', NoteCategory.cafe, <PlaceEventType>[PlaceEventType.save, PlaceEventType.save], now, slot: 'morning'),
        historyOf('c2', NoteCategory.cafe, <PlaceEventType>[PlaceEventType.save], now, slot: 'evening'),
      ]);

      expect(p.slotAffinity(NoteCategory.cafe, 'morning'), 1.0);
      expect(p.slotAffinity(NoteCategory.cafe, 'evening'), closeTo(0.5, 1e-9));
      expect(p.slotAffinity(NoteCategory.cafe, 'noon'), 0.0);
      expect(p.slotAffinity(NoteCategory.food, 'morning'), 0.0);
    });

    test('visitCount đếm số lượt ghé thật', () {
      final UserProfile p = build(history: <PlaceHistoryEntry>[
        historyOf('a', NoteCategory.food, <PlaceEventType>[PlaceEventType.visit, PlaceEventType.visit, PlaceEventType.open], now),
      ]);

      expect(p.visitCount('a'), 2);
      expect(p.visitCount('b'), 0);
    });
  });
}
