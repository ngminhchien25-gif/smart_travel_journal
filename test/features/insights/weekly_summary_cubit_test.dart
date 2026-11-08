// test/features/insights/weekly_summary_cubit_test.dart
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
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/journey/domain/repositories/journey_repository.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/get_journeys.dart';

import '../../helpers/trip_test_data.dart';

class FakeRepo extends Fake implements JourneyRepository {
  Either<Failure, List<Journey>> result = const Right<Failure, List<Journey>>(
    <Journey>[],
  );

  @override
  Future<Either<Failure, List<Journey>>> getJourneys() async => result;
}

class FakeArchive implements TripArchive {
  final Map<String, List<TrackPoint>> raw = <String, List<TrackPoint>>{};

  @override
  Future<void> saveRaw(String id, List<TrackPoint> r) async => raw[id] = r;

  @override
  List<TrackPoint>? readRaw(String id) => raw[id];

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

Journey journey(String id, {Duration ago = const Duration(seconds: 10)}) =>
    Journey(id: id, name: id, startedAt: baseTime.subtract(ago));

void main() {
  late FakeRepo repo;
  late FakeArchive archive;

  setUp(() {
    repo = FakeRepo();
    archive = FakeArchive();
  });

  List<TrackPoint> track() {
    final List<TrackPoint> walk = line(speed: 1.4, count: 38, stepSec: 8);
    final List<TrackPoint> motor = line(
      lat0: walk.last.position.latitude + 40 / mPerDeg,
      speed: 12,
      count: 60,
      stepSec: 5,
      startSec: 1496,
    );
    return <TrackPoint>[...walk, ...motor];
  }

  WeeklySummaryCubit build({Future<NamedPlace?> Function(LatLng)? nameOf}) =>
      WeeklySummaryCubit(
        getJourneys: GetJourneys(repo),
        archive: archive,
        corrections: FakeCorrections(),
        classifier: toyClassifier,
        nameOf: nameOf ?? (LatLng p) async => null,
        clock: () => baseTime.add(const Duration(hours: 2)),
      );

  test('không có hành trình nào: sẵn sàng với thống kê rỗng', () async {
    final WeeklySummaryCubit c = build();

    await c.load();

    expect(c.state.status, WeeklySummaryStatus.ready);
    expect(c.state.stats.tripCount, 0);
    await c.close();
  });

  test('đọc danh sách hành trình lỗi: báo lỗi', () async {
    repo.result = const Left<Failure, List<Journey>>(CacheFailure('lỗi'));
    final WeeklySummaryCubit c = build();

    await c.load();

    expect(c.state.status, WeeklySummaryStatus.failure);
    expect(c.state.message, isNotNull);
    await c.close();
  });

  test('chuyến chưa có dữ liệu GPS thô: không tính, chỉ đếm', () async {
    repo.result = Right<Failure, List<Journey>>(<Journey>[journey('j1')]);
    final WeeklySummaryCubit c = build();

    await c.load();

    expect(c.state.tripsWithoutData, 1);
    expect(c.state.stats.tripCount, 0);
    await c.close();
  });

  test(
    'chuyến có dữ liệu: tổng hợp quãng đường theo phương tiện và điểm dừng',
    () async {
      repo.result = Right<Failure, List<Journey>>(<Journey>[journey('j1')]);
      archive.raw['j1'] = track();
      final WeeklySummaryCubit c = build();

      await c.load();

      final PeriodStats s = c.state.stats;
      expect(s.tripCount, 1);
      expect(s.distanceByMode['walk'], closeTo(1.4 * 296, 5));
      expect(s.distanceByMode['motor'], closeTo(12 * 5 * 59, 20));
      expect(s.stayCount, 1);
      await c.close();
    },
  );

  test(
    'đổi kỳ: chuyến cách đây 10 ngày không có trong 7 ngày, có trong 30 ngày',
    () async {
      repo.result = Right<Failure, List<Journey>>(<Journey>[
        journey('j1', ago: const Duration(days: 10)),
      ]);
      archive.raw['j1'] = track();
      final WeeklySummaryCubit c = build();
      await c.load();
      expect(c.state.stats.tripCount, 0);

      await c.setPeriod(StatsPeriod.days30);
      expect(c.state.stats.tripCount, 1);

      await c.setPeriod(StatsPeriod.days7);
      expect(c.state.stats.tripCount, 0);
      await c.close();
    },
  );

  test('đặt tên nơi hay dừng', () async {
    repo.result = Right<Failure, List<Journey>>(<Journey>[journey('j1')]);
    archive.raw['j1'] = track();
    final WeeklySummaryCubit c = build(
      nameOf: (LatLng p) async =>
          NamedPlace(name: 'Quán A', position: p, fromNote: false),
    );

    await c.load();

    expect(c.state.names.values.single.name, 'Quán A');
    await c.close();
  });

  test('đặt tên lỗi: vẫn hiện thống kê, chỉ chưa có tên', () async {
    repo.result = Right<Failure, List<Journey>>(<Journey>[journey('j1')]);
    archive.raw['j1'] = track();
    final WeeklySummaryCubit c = build(
      nameOf: (LatLng p) async => throw StateError('Overpass lỗi'),
    );

    await c.load();

    expect(c.state.status, WeeklySummaryStatus.ready);
    expect(c.state.stats.tripCount, 1);
    expect(c.state.names, isEmpty);
    await c.close();
  });
}
