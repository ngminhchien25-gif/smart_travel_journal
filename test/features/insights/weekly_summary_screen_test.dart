// test/features/insights/weekly_summary_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/insights/domain/period_stats.dart';
import 'package:smart_travel_journal/features/insights/domain/stay_namer.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_archive.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_correction.dart';
import 'package:smart_travel_journal/features/insights/presentation/cubit/weekly_summary_cubit.dart';
import 'package:smart_travel_journal/features/insights/presentation/cubit/weekly_summary_state.dart';
import 'package:smart_travel_journal/features/insights/presentation/screens/weekly_summary_screen.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/journey/domain/repositories/journey_repository.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/get_journeys.dart';

import '../../helpers/trip_test_data.dart';

class FakeRepo extends Fake implements JourneyRepository {
  @override
  Future<Either<Failure, List<Journey>>> getJourneys() async =>
      const Right<Failure, List<Journey>>(<Journey>[]);
}

class FakeArchive implements TripArchive {
  @override
  Future<void> saveRaw(String id, List<TrackPoint> r) async {}

  @override
  List<TrackPoint>? readRaw(String id) => null;

  @override
  Future<void> addLabel(String id, int t, String m) async {}

  @override
  List<ModeLabelEvent> readLabels(String id) => const <ModeLabelEvent>[];
}

class FakeCorrections implements TripCorrectionStore {
  @override
  List<TripCorrection> read(String id) => const <TripCorrection>[];

  @override
  Future<void> save(String id, TripCorrection c) async {}
}

const LatLng here = LatLng(10, 106.7);

final PeriodStats stats = PeriodStats(
  tripCount: 2,
  distanceByMode: const <String, double>{'walk': 1200, 'motor': 5300},
  distanceByDay: <DateTime, double>{
    DateTime(2026, 10, 26): 3000,
    DateTime(2026, 10, 27): 3500,
  },
  movingTime: const Duration(minutes: 50),
  stayTime: const Duration(hours: 3),
  gapTime: const Duration(minutes: 10),
  stayCount: 4,
  places: const <PlaceCluster>[
    PlaceCluster(
      center: here,
      visits: 3,
      totalTime: Duration(hours: 3),
      lastVisitMs: 1,
    ),
  ],
);

void main() {
  Future<WeeklySummaryCubit> pump(
    WidgetTester tester,
    WeeklySummaryState s,
  ) async {
    final WeeklySummaryCubit cubit = WeeklySummaryCubit(
      getJourneys: GetJourneys(FakeRepo()),
      archive: FakeArchive(),
      corrections: FakeCorrections(),
      classifier: toyClassifier,
      nameOf: (LatLng p) async => null,
    )..seed(s);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<WeeklySummaryCubit>.value(
          value: cubit,
          child: const WeeklySummaryScreen(),
        ),
      ),
    );
    return cubit;
  }

  testWidgets('đang tải: hiện vòng chờ', (WidgetTester tester) async {
    await pump(tester, const WeeklySummaryState());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('chưa có chuyến nào: báo rõ và nhắc chuyến cũ không được tính', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      const WeeklySummaryState(
        status: WeeklySummaryStatus.ready,
        tripsWithoutData: 2,
      ),
    );

    expect(find.byKey(const ValueKey<String>('weekly_empty')), findsOneWidget);
    expect(
      find.text('2 chuyến cũ chưa có dữ liệu GPS đầy đủ nên không được tính.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'có dữ liệu: tổng, theo phương tiện, theo ngày, nơi hay dừng, mất tín hiệu',
    (WidgetTester tester) async {
      await pump(
        tester,
        WeeklySummaryState(
          status: WeeklySummaryStatus.ready,
          stats: stats,
          names: <LatLng, NamedPlace>{
            here: NamedPlace(name: 'Quán net', position: here, fromNote: true),
          },
        ),
      );

      expect(find.text('6,50 km'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('mode_row_walk')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('mode_row_motor')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('day_row_26/10')),
        findsOneWidget,
      );
      expect(find.text('Quán net'), findsOneWidget);
      expect(find.text('3 lần · 3 giờ 00 phút'), findsOneWidget);
      expect(
        find.text('Mất tín hiệu GPS 10 phút (không tính vào các số trên).'),
        findsOneWidget,
      );
    },
  );

  testWidgets('nơi chưa có tên: hiện nhãn mặc định', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      WeeklySummaryState(status: WeeklySummaryStatus.ready, stats: stats),
    );

    expect(find.text('Nơi dừng chưa có tên'), findsOneWidget);
  });

  testWidgets('chạm "30 ngày": đổi kỳ', (WidgetTester tester) async {
    final WeeklySummaryCubit c = await pump(
      tester,
      const WeeklySummaryState(status: WeeklySummaryStatus.ready),
    );

    await tester.tap(find.byKey(const ValueKey<String>('period_days30')));
    await tester.pump();

    expect(c.state.period, StatsPeriod.days30);
  });

  testWidgets('lỗi: có nút thử lại', (WidgetTester tester) async {
    await pump(
      tester,
      const WeeklySummaryState(
        status: WeeklySummaryStatus.failure,
        message: 'Không đọc được danh sách hành trình.',
      ),
    );

    expect(find.text('Không đọc được danh sách hành trình.'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
  });
}
