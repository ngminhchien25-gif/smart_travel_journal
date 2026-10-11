import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/recommendation_reason.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/time_slot.dart';
import 'package:smart_travel_journal/features/recommendation/presentation/recommendation_text.dart';

void main() {
  group('reasonText', () {
    test('khoảng cách', () {
      expect(reasonText(const NearbyReason(300)), 'Cách 300 m');
      expect(reasonText(const NearbyReason(1250)), 'Cách 1,25 km');
    });

    test('danh mục ưa thích viết thường', () {
      expect(reasonText(const FavoriteCategoryReason(NoteCategory.cafe)),
          'Bạn hay ghi chú cà phê');
      expect(reasonText(const FavoriteCategoryReason(NoteCategory.food)),
          'Bạn hay ghi chú ăn uống');
    });

    test('khung giờ', () {
      expect(reasonText(const GoodTimeReason(TimeSlot.morning)), 'Hợp buổi sáng');
      expect(reasonText(const GoodTimeReason(TimeSlot.night)), 'Hợp ban đêm');
    });

    test('đánh giá cao dùng dấu phẩy', () {
      expect(reasonText(const HighlyRatedReason(4.54)), 'Đánh giá cao (4,5)');
    });
  });

  test('slotLabel đủ năm khung giờ, không trùng nhau', () {
    final Set<String> labels = TimeSlot.values.map(slotLabel).toSet();
    expect(labels, hasLength(TimeSlot.values.length));
  });

  test('scorePercent làm tròn', () {
    expect(scorePercent(0.8125), '81%');
    expect(scorePercent(0), '0%');
    expect(scorePercent(1), '100%');
  });

  test('radiusLabel', () {
    expect(radiusLabel(500), '500 m');
    expect(radiusLabel(1000), '1 km');
    expect(radiusLabel(5000), '5 km');
  });

  test('weightText', () {
    expect(weightText(0.35), '0,35');
    expect(weightText(0.5), '0,50');
  });
}