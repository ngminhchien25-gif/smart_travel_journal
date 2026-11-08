import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/domain/mode_classifier.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

/// Cây đồ chơi: tốc độ p85 dưới 2 m/s là đi bộ, còn lại là xe cơ giới.
const ModeClassifier toy = ModeClassifier(
  DecisionTree(
    feature: <int>[2, -1, -1],
    threshold: <double>[2.0, -2.0, -2.0],
    left: <int>[1, -1, -1],
    right: <int>[2, -1, -1],
    klass: <int>[0, 0, 3],
    proba: <double>[0.25, 0.25, 0.25, 0.25, 1, 0, 0, 0, 0, 0, 0, 1],
  ),
  <String>['walk', 'bike', 'bus', 'motor'],
);

const double mPerDeg = 111320.0;
final DateTime base = DateTime.utc(2026, 10, 26, 8);

/// Đi thẳng về phía bắc từ [lat0] với tốc độ [speed] m/s, một điểm mỗi [stepSec] giây.
List<TrackPoint> line({
  double lat0 = 10.0,
  required double speed,
  required int count,
  required double stepSec,
  double startSec = 0,
}) => <TrackPoint>[
  for (int i = 0; i < count; i++)
    TrackPoint(
      position: LatLng(lat0 + speed * stepSec * i / mPerDeg, 106.7),
      accuracyM: 5,
      timestamp: base.add(
        Duration(milliseconds: ((startSec + i * stepSec) * 1000).round()),
      ),
    ),
];

void main() {
  test('đi bộ, dừng 20 phút, rồi chạy xe: ba đoạn đúng thứ tự', () {
    final List<TrackPoint> walk = line(
      speed: 1.4,
      count: 38,
      stepSec: 8,
    ); // 0..296 s
    final List<TrackPoint> motor = line(
      lat0:
          walk.last.position.latitude + 40 / mPerDeg, // cách 40 m sau khi dừng
      speed: 12,
      count: 60,
      stepSec: 5,
      startSec: 1496,
    );

    final List<TripSegment> segs = analyzeTrip(<TrackPoint>[
      ...walk,
      ...motor,
    ], toy);

    expect(segs.map((TripSegment s) => s.runtimeType).toList(), <Type>[
      TripLeg,
      TripStay,
      TripLeg,
    ]);

    final TripLeg first = segs[0] as TripLeg;
    expect(first.mode, 'walk');
    expect(first.distanceM, closeTo(1.4 * 296, 5));

    final TripStay stay = segs[1] as TripStay;
    expect(stay.startMs, walk.last.timestamp.millisecondsSinceEpoch);
    expect(stay.endMs, motor.first.timestamp.millisecondsSinceEpoch);
    expect(stay.duration, const Duration(seconds: 1200));

    final TripLeg last = segs[2] as TripLeg;
    expect(last.mode, 'motor');
    expect(last.distanceM, closeTo(12 * 5 * 59, 20));
  });

  test(
    'khoảng trống dài mà vị trí nhảy xa là mất tín hiệu, không phải điểm dừng',
    () {
      final List<TrackPoint> a = line(speed: 1.4, count: 38, stepSec: 8);
      final List<TrackPoint> b = line(
        lat0: a.last.position.latitude + 3000 / mPerDeg,
        speed: 1.4,
        count: 38,
        stepSec: 8,
        startSec: 296 + 600,
      );

      final List<TripSegment> segs = analyzeTrip(<TrackPoint>[...a, ...b], toy);

      expect(segs.map((TripSegment s) => s.runtimeType).toList(), <Type>[
        TripLeg,
        TripGap,
        TripLeg,
      ]);
    },
  );

  test('dưới 2 điểm: không có đoạn nào', () {
    expect(analyzeTrip(const <TrackPoint>[], toy), isEmpty);
    expect(analyzeTrip(line(speed: 1, count: 1, stepSec: 5), toy), isEmpty);
  });

  test('đoạn quá ít điểm để chạy mô hình và đi chậm: quy tắc dự phòng cho là đi bộ', () {
    final List<TripSegment> segs = analyzeTrip(
      line(speed: 1.5, count: 3, stepSec: 30),
      toy,
    ); // ~90 m, 1,5 m/s

    expect(segs, hasLength(1));
    expect((segs.single as TripLeg).mode, 'walk');
  });

  test('đoạn quá ít điểm nhưng nhanh: vẫn là "unknown"', () {
    final List<TripSegment> segs = analyzeTrip(
      line(speed: 8, count: 3, stepSec: 30),
      toy,
    );

    expect(segs, hasLength(1));
    expect((segs.single as TripLeg).mode, 'unknown');
  });

  test('đoạn quá ít điểm và quá gần: bỏ như nhiễu', () {
    expect(analyzeTrip(line(speed: 0.1, count: 3, stepSec: 30), toy), isEmpty);
  });

  test('điểm đưa vào lộn xộn thứ tự: kết quả vẫn đúng', () {
    final List<TrackPoint> walk = line(speed: 1.4, count: 38, stepSec: 8);

    final List<TripSegment> segs = analyzeTrip(walk.reversed.toList(), toy);

    expect(segs, hasLength(1));
    expect((segs.single as TripLeg).mode, 'walk');
  });
}
