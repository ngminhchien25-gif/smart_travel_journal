import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/domain/mode_classifier.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

import '../../helpers/trip_test_data.dart';

TrackPoint at(double sec, double meters) => TrackPoint(
  position: LatLng(10.0 + meters / mPerDeg, 106.7),
  accuracyM: 12,
  timestamp: baseTime.add(Duration(milliseconds: (sec * 1000).round())),
);

/// Đi bộ 1 m/s, thưa 13 giây một điểm (như dữ liệu thật), trừ một đoạn dày 8 điểm cách nhau 5 giây chạy
/// 3 m/s (tay vung, GPS nhảy). Đoạn này là cửa sổ DUY NHẤT chạy được mô hình và cây đồ chơi gán là motor.
List<TrackPoint> sparseWalkWithOneFastBurst() {
  final List<TrackPoint> p = <TrackPoint>[];
  for (double t = 0; t < 170; t += 13) {
    p.add(at(t, t));
  }
  for (int k = 0; k < 8; k++) {
    p.add(at(180.0 + 5 * k, 180.0 + 15 * k));
  }
  double lastT = 215;
  double lastM = 285;
  for (double t = 228; t < 480; t += 13) {
    lastM += (t - lastT) * 1.0;
    lastT = t;
    p.add(at(t, lastM));
  }
  return p;
}

List<TrackPoint> denseRide() => <TrackPoint>[
  for (int k = 0; k < 60; k++) at(5.0 * k, 12.0 * 5 * k),
];

void main() {
  test(
    'điều kiện của bài test: chỉ một cửa sổ dùng được và cây gán là motor',
    () {
      final List<ModeWindow> w = classifyTrack(
        sparseWalkWithOneFastBurst(),
        toyClassifier,
      );

      expect(w, hasLength(1));
      expect(w.single.mode, 'motor');
    },
  );

  test('một cửa sổ lẻ không được gán nhãn cho cả đoạn đi bộ thưa', () {
    final List<TripSegment> segs = analyzeTrip(
      sparseWalkWithOneFastBurst(),
      toyClassifier,
    );

    expect(segs, hasLength(1));
    expect((segs.single as TripLeg).mode, 'walk');
  });

  test('tắt quy tắc (sparseWindowCoverage = 0): trở về hành vi cũ, cả đoạn theo cửa sổ lẻ', () {
    final List<TripSegment> segs = analyzeTrip(
      sparseWalkWithOneFastBurst(),
      toyClassifier,
      config: const TripAnalysisConfig(sparseWindowCoverage: 0),
    );

    expect((segs.single as TripLeg).mode, 'motor');
  });

  test('đoạn chạy xe dày điểm không bị ảnh hưởng', () {
    final List<TripSegment> segs = analyzeTrip(denseRide(), toyClassifier);

    expect(segs, hasLength(1));
    expect((segs.single as TripLeg).mode, 'motor');
  });
}
