import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

import '../../helpers/trip_test_data.dart';

void main() {
  final List<TrackPoint> walk = line(speed: 1.4, count: 38, stepSec: 8); // 0..296 s

  List<Type> types(List<TripSegment> s) =>
      s.map((TripSegment e) => e.runtimeType).toList();

  test('đứng yên trước điểm đầu tiên: có điểm dừng ở đầu chuyến', () {
    final List<TripSegment> segs = analyzeTrip(
      walk,
      toyClassifier,
      startedAt: baseTime.subtract(const Duration(seconds: 600)),
    );

    expect(types(segs), <Type>[TripStay, TripLeg]);
    final TripStay s = segs.first as TripStay;
    expect(s.duration, const Duration(seconds: 600));
    expect(s.position, walk.first.position);
  });

  test('trước điểm đầu tiên chưa tới ngưỡng dừng: không có điểm dừng', () {
    final List<TripSegment> segs = analyzeTrip(
      walk,
      toyClassifier,
      startedAt: baseTime.subtract(const Duration(seconds: 100)),
    );

    expect(types(segs), <Type>[TripLeg]);
  });

  test('đứng yên sau điểm cuối: có điểm dừng ở cuối chuyến', () {
    final List<TripSegment> segs = analyzeTrip(
      walk,
      toyClassifier,
      endedAt: walk.last.timestamp.add(const Duration(seconds: 400)),
    );

    expect(types(segs), <Type>[TripLeg, TripStay]);
    final TripStay s = segs.last as TripStay;
    expect(s.duration, const Duration(seconds: 400));
    expect(s.position, walk.last.position);
  });

  test('không truyền thời điểm bắt đầu và kết thúc: kết quả như cũ', () {
    expect(types(analyzeTrip(walk, toyClassifier)), <Type>[TripLeg]);
  });
}