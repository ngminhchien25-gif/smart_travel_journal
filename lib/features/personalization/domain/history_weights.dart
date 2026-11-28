import 'dart:math' as math;

import '../../places/domain/entities/place_event.dart';

/// Trọng số của từng loại tín hiệu. Càng cho thấy người dùng thật sự quan tâm hoặc đã tới thì càng nặng;
/// `dismiss` (bỏ qua) là tín hiệu âm.
const Map<PlaceEventType, double> kEventWeights = <PlaceEventType, double>{
  PlaceEventType.impression: 0.1,
  PlaceEventType.open: 1,
  PlaceEventType.searchClick: 2,
  PlaceEventType.directions: 3,
  PlaceEventType.save: 4,
  PlaceEventType.visit: 5,
  PlaceEventType.dismiss: -2,
};

/// Bán rã: sau chừng này thời gian, một tín hiệu chỉ còn một nửa sức nặng.
const Duration kHistoryHalfLife = Duration(days: 30);

/// `0,5^(tuổi / bán rã)`. Tín hiệu mới (hoặc ở tương lai) có hệ số 1.
double decayFactor(Duration age, {Duration halfLife = kHistoryHalfLife}) {
  if (age <= Duration.zero) return 1.0;
  return math.pow(0.5, age.inMicroseconds / halfLife.inMicroseconds).toDouble();
}
