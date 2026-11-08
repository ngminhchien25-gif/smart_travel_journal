// test/features/insights/period_stats_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/geo/geo_utils.dart';
import 'package:smart_travel_journal/features/insights/domain/period_stats.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_correction.dart';

const double mPerDeg = 111320.0;

LatLng north(double m) => LatLng(10.0 + m / mPerDeg, 106.7);

/// Mốc thời gian theo giờ địa phương trong tháng 10/2026.
int ms(int day, int hour, [int minute = 0]) =>
    DateTime(2026, 10, day, hour, minute).millisecondsSinceEpoch;

TripLeg leg(int s, int e, String mode, double dist) => TripLeg(
  startMs: s,
  endMs: e,
  mode: mode,
  distanceM: dist,
  path: const <LatLng>[],
);

TripStay stay(int s, int e, LatLng p) =>
    TripStay(startMs: s, endMs: e, position: p);

TripGap gap(int s, int e) =>
    TripGap(startMs: s, endMs: e, from: north(0), to: north(5000));

AnalyzedTrip trip(
  int day,
  List<TripSegment> segs, {
  int hour = 8,
  List<TripCorrection> corrections = const <TripCorrection>[],
}) => AnalyzedTrip(
  journeyId: 'j$day',
  startedAt: DateTime(2026, 10, day, hour),
  segments: segs,
  corrections: corrections,
);

void main() {
  test('không có chuyến nào: thống kê rỗng', () {
    expect(computePeriodStats(const <AnalyzedTrip>[]), const PeriodStats());
  });

  group('tổng hợp một chuyến', () {
    final AnalyzedTrip t = trip(26, <TripSegment>[
      leg(ms(26, 8), ms(26, 8, 10), 'walk', 400),
      stay(ms(26, 8, 10), ms(26, 8, 30), north(0)),
      leg(ms(26, 8, 30), ms(26, 8, 40), 'motor', 3500),
      gap(ms(26, 8, 40), ms(26, 8, 50)),
    ]);

    test('quãng đường theo phương tiện, thời gian di chuyển, đứng yên, mất tín hiệu', () {
      final PeriodStats s = computePeriodStats(<AnalyzedTrip>[t]);

      expect(s.tripCount, 1);
      expect(s.distanceByMode, <String, double>{'walk': 400, 'motor': 3500});
      expect(s.totalDistanceM, 3900);
      expect(s.movingTime, const Duration(minutes: 20));
      expect(s.stayTime, const Duration(minutes: 20));
      expect(s.gapTime, const Duration(minutes: 10));
      expect(s.stayCount, 1);
    });

    test('lần sửa phương tiện được tính vào tổng', () {
      final PeriodStats s = computePeriodStats(<AnalyzedTrip>[
        trip(
          26,
          t.segments,
          corrections: <TripCorrection>[
            TripCorrection(ms(26, 8, 30), ms(26, 8, 40), 'motorbike'),
          ],
        ),
      ]);

      expect(s.distanceByMode, <String, double>{
        'walk': 400,
        'motorbike': 3500,
      });
    });

    test('đoạn "unknown" được tính riêng', () {
      final PeriodStats s = computePeriodStats(<AnalyzedTrip>[
        trip(26, <TripSegment>[leg(ms(26, 8), ms(26, 8, 2), 'unknown', 90)]),
      ]);

      expect(s.distanceByMode, <String, double>{'unknown': 90});
    });
  });

  group('lọc theo khoảng thời gian', () {
    final List<AnalyzedTrip> trips = <AnalyzedTrip>[
      trip(24, <TripSegment>[leg(ms(24, 8), ms(24, 9), 'walk', 100)]),
      trip(25, <TripSegment>[leg(ms(25, 8), ms(25, 9), 'walk', 200)]),
      trip(31, <TripSegment>[leg(ms(31, 8), ms(31, 9), 'walk', 400)]),
    ];

    test('bắt đầu từ mốc "từ" thì được tính, tới mốc "đến" thì không', () {
      final PeriodStats s = computePeriodStats(
        trips,
        from: DateTime(2026, 10, 25, 8),
        to: DateTime(2026, 10, 31, 8),
      );

      expect(s.tripCount, 1);
      expect(s.totalDistanceM, 200);
    });

    test('không giới hạn: tính hết', () {
      expect(computePeriodStats(trips).tripCount, 3);
    });
  });

  test('quãng đường theo ngày địa phương', () {
    final PeriodStats s = computePeriodStats(<AnalyzedTrip>[
      trip(26, <TripSegment>[leg(ms(26, 8), ms(26, 9), 'walk', 300)]),
      trip(27, <TripSegment>[
        leg(ms(27, 9), ms(27, 10), 'walk', 500),
        leg(ms(27, 11), ms(27, 12), 'motor', 1000),
      ]),
    ]);

    expect(s.distanceByDay, <DateTime, double>{
      DateTime(2026, 10, 26): 300,
      DateTime(2026, 10, 27): 1500,
    });
  });

  group('nơi hay dừng', () {
    test(
      'các điểm dừng gần nhau gộp thành một nơi, tâm lệch theo thời gian dừng',
      () {
        final PeriodStats s = computePeriodStats(<AnalyzedTrip>[
          trip(26, <TripSegment>[
            stay(ms(26, 8), ms(26, 8, 10), north(0)), // 600 s
            stay(ms(26, 9), ms(26, 9, 5), north(60)), // 300 s, cách 60 m
            stay(ms(26, 10), ms(26, 10, 3), north(500)),
          ]),
        ]);

        expect(s.places, hasLength(2));
        final PlaceCluster main = s.places.first;
        expect(main.visits, 2);
        expect(main.totalTime, const Duration(minutes: 15));
        expect(haversineM(main.center, north(20)), lessThan(1));
        expect(s.places.last.visits, 1);
      },
    );

    test('xếp theo tổng thời gian dừng giảm dần', () {
      final PeriodStats s = computePeriodStats(<AnalyzedTrip>[
        trip(26, <TripSegment>[
          stay(ms(26, 8), ms(26, 8, 5), north(0)),
          stay(ms(26, 9), ms(26, 10), north(1000)),
        ]),
      ]);

      expect(s.places.first.totalTime, const Duration(hours: 1));
    });

    test('hai điểm dừng cách nhau trên 100 m là hai nơi khác nhau', () {
      final PeriodStats s = computePeriodStats(<AnalyzedTrip>[
        trip(26, <TripSegment>[
          stay(ms(26, 8), ms(26, 8, 10), north(0)),
          stay(ms(26, 9), ms(26, 9, 10), north(150)),
        ]),
      ]);

      expect(s.places, hasLength(2));
    });
  });

  group('periodRange', () {
    final DateTime now = DateTime(2026, 10, 31, 15, 30);

    test('7 ngày: từ 7 ngày trước 0 giờ tới hết hôm nay', () {
      final ({DateTime? from, DateTime? to}) r = periodRange(
        StatsPeriod.days7,
        now,
      );

      expect(r.from, DateTime(2026, 10, 25));
      expect(r.to, DateTime(2026, 11, 1));
    });

    test('30 ngày', () {
      expect(periodRange(StatsPeriod.days30, now).from, DateTime(2026, 10, 2));
    });

    test('tất cả: không giới hạn', () {
      final ({DateTime? from, DateTime? to}) r = periodRange(
        StatsPeriod.all,
        now,
      );

      expect(r.from, isNull);
      expect(r.to, isNull);
    });
  });
}
