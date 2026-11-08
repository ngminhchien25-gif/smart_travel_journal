import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

import '../../helpers/trip_test_data.dart';

void main() {
  final List<TrackPoint> walk = line(
    speed: 1.4,
    count: 38,
    stepSec: 8,
  ); // 0..296 s

  List<Type> types(List<TripSegment> s) =>
      s.map((TripSegment e) => e.runtimeType).toList();
  group('khoảng trống ở đầu hoặc cuối chuyến', () {
    test(
      'quá 30 phút trước điểm đầu tiên: mất tín hiệu, không phải điểm dừng',
      () {
        final List<TripSegment> segs = analyzeTrip(
          walk,
          toyClassifier,
          startedAt: baseTime.subtract(const Duration(seconds: 3600)),
        );

        expect(types(segs), <Type>[TripGap, TripLeg]);
        expect(segs.first.duration, const Duration(seconds: 3600));
      },
    );

    test('quá 30 phút sau điểm cuối: mất tín hiệu', () {
      final List<TripSegment> segs = analyzeTrip(
        walk,
        toyClassifier,
        endedAt: walk.last.timestamp.add(const Duration(seconds: 2000)),
      );

      expect(types(segs), <Type>[TripLeg, TripGap]);
    });

    test('đúng 30 phút vẫn là điểm dừng', () {
      final List<TripSegment> segs = analyzeTrip(
        walk,
        toyClassifier,
        startedAt: baseTime.subtract(const Duration(seconds: 1800)),
      );

      expect(types(segs), <Type>[TripStay, TripLeg]);
    });
  });

  group('điểm dừng ở hai nơi khác nhau', () {
    TrackPoint at(double meters, int sec) => TrackPoint(
      position: LatLng(10.0 + meters / mPerDeg, 106.7),
      accuracyM: 5,
      timestamp: baseTime.add(Duration(seconds: sec)),
    );

    test(
      'cafe rồi nhà thờ cách 108 m, ngăn bởi một điểm GPS: giữ hai điểm dừng',
      () {
        // Dựa trên chuyến thật ngày 01/11: dừng 743 s rồi 2494 s.
        final List<TripSegment> segs = analyzeTrip(<TrackPoint>[
          at(0, 0),
          at(108, 743),
          at(114, 3237),
        ], toyClassifier);

        expect(types(segs), <Type>[TripStay, TripStay]);
      },
    );

    test(
      'khoảng trống 181 giây dưới ngưỡng 210 giây: không phải điểm dừng',
      () {
        final List<TripSegment> segs = analyzeTrip(<TrackPoint>[
          at(0, 0),
          at(47, 181),
          at(60, 188),
        ], toyClassifier);

        expect(types(segs), <Type>[TripLeg]);
        expect((segs.single as TripLeg).mode, 'walk');
      },
    );
  });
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
  group('gộp điểm dừng liền kề', () {
    test('một điểm GPS lẻ giữa lúc đứng yên không cắt đôi điểm dừng', () {
      final TrackPoint jitter = TrackPoint(
        position: LatLng(walk.last.position.latitude + 12 / mPerDeg, 106.7),
        accuracyM: 5,
        timestamp: walk.last.timestamp.add(const Duration(seconds: 600)),
      );

      final List<TripSegment> segs = analyzeTrip(
        <TrackPoint>[...walk, jitter],
        toyClassifier,
        endedAt: jitter.timestamp.add(const Duration(seconds: 700)),
      );

      expect(types(segs), <Type>[TripLeg, TripStay]);
      expect((segs.last as TripStay).duration, const Duration(seconds: 1300));
    });

    test('hai điểm dừng cách xa nhau thì không gộp', () {
      TrackPoint at(double meters, int sec) => TrackPoint(
        position: LatLng(10.0 + meters / mPerDeg, 106.7),
        accuracyM: 5,
        timestamp: baseTime.add(Duration(seconds: sec)),
      );

      final List<TripSegment> segs = analyzeTrip(<TrackPoint>[
        at(0, 0),
        at(190, 600),
        at(380, 1200),
      ], toyClassifier);

      expect(types(segs), <Type>[TripStay, TripStay]);
    });
  });
}
