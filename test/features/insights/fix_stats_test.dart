// test/features/insights/fix_stats_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/insights/data/hive_fix_stats_store.dart';
import 'package:smart_travel_journal/features/insights/data/hive_trip_data_eraser.dart';
import 'package:smart_travel_journal/features/insights/domain/fix_stats.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/journey/domain/services/location_tracker.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/discard_journey.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/finish_journey.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/get_active_track.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/get_journeys.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/record_track_point.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/start_journey.dart';
import 'package:smart_travel_journal/features/journey/presentation/bloc/journey_bloc.dart';
import 'package:smart_travel_journal/features/journey/presentation/bloc/journey_event.dart';

class MockTracker extends Mock implements LocationTracker {}

class MockStart extends Mock implements StartJourney {}

class MockRecord extends Mock implements RecordTrackPoint {}

class MockFinish extends Mock implements FinishJourney {}

class MockDiscard extends Mock implements DiscardJourney {}

class MockGetActive extends Mock implements GetActiveJourney {}

class MockGetTrack extends Mock implements GetActiveTrack {}

TrackPoint fix(int sec, {double accuracy = 10, double lat = 10.0}) =>
    TrackPoint(
      position: LatLng(lat, 106.7),
      accuracyM: accuracy,
      timestamp: DateTime.utc(2026, 10, 26, 8).add(Duration(seconds: sec)),
    );

void main() {
  group('FixStats', () {
    FixStats add(FixStats s, int sec, double acc, bool ok) => s.add(
      timeMs: sec * 1000,
      accuracyM: acc,
      isAccepted: ok,
      accuracyLimitM: 30,
    );

    test('vị trí được nhận chỉ tăng bộ đếm nhận', () {
      final FixStats s = add(const FixStats(), 0, 10, true);

      expect(
        (s.total, s.accepted, s.rejectedByAccuracy, s.rejectedOther),
        (1, 1, 0, 0),
      );
    });

    test('bị loại và sai số vượt giới hạn: tính vào "sai số", ghi nhận sai số lớn nhất', () {
      FixStats s = add(const FixStats(), 0, 50, false);
      s = add(s, 1, 80, false);
      s = add(s, 2, 40, false);

      expect(s.rejectedByAccuracy, 3);
      expect(s.rejectedOther, 0);
      expect(s.maxRejectedAccuracyM, 80);
    });

    test('bị loại dù sai số tốt: tính vào "lý do khác"', () {
      final FixStats s = add(const FixStats(), 0, 10, false);

      expect((s.rejectedByAccuracy, s.rejectedOther), (0, 1));
      expect(s.maxRejectedAccuracyM, 0);
    });

    test('đúng bằng giới hạn không bị coi là sai số lớn', () {
      expect(add(const FixStats(), 0, 30, false).rejectedOther, 1);
    });

    test('khoảng im lặng dài nhất giữa hai lần gửi', () {
      FixStats s = add(const FixStats(), 0, 10, true);
      s = add(s, 5, 10, true);
      s = add(s, 125, 10, true);
      s = add(s, 130, 10, true);

      expect(s.longestSilenceMs, 120000);
    });

    test('lần gửi đầu tiên chưa tạo khoảng im lặng', () {
      expect(add(const FixStats(), 100, 10, true).longestSilenceMs, 0);
    });

    test('chuyển sang JSON rồi đọc lại giữ nguyên các số', () {
      final FixStats s = add(add(const FixStats(), 0, 50, false), 90, 10, true);

      final FixStats? back = FixStats.fromJson(s.toJson());

      expect(back?.total, 2);
      expect(back?.rejectedByAccuracy, 1);
      expect(back?.longestSilenceMs, 90000);
      expect(back?.maxRejectedAccuracyM, 50);
    });

    test('JSON hỏng: trả null', () {
      expect(FixStats.fromJson('xyz'), isNull);
      expect(FixStats.fromJson(<String, Object?>{'total': 'x'}), isNull);
    });
  });

  group('lưu trữ', () {
    late Directory dir;
    late Box<String> box;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('fix_stats_test');
      Hive.init(dir.path);
      box = await Hive.openBox<String>('a');
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test(
      'lưu rồi đọc lại; chuyến khác không lẫn; dữ liệu hỏng trả null',
      () async {
        final HiveFixStatsStore store = HiveFixStatsStore(box);
        await store.save(
          'j1',
          const FixStats(total: 7, accepted: 5, rejectedByAccuracy: 2),
        );
        await box.put('fix:j3', 'không phải json');

        expect(store.read('j1')?.total, 7);
        expect(store.read('j2'), isNull);
        expect(store.read('j3'), isNull);
      },
    );

    test(
      'xóa dữ liệu hành trình cũng xóa thống kê vị trí, và dọn bản mồ côi',
      () async {
        final HiveFixStatsStore store = HiveFixStatsStore(box);
        final Box<String> other = await Hive.openBox<String>('b');
        final HiveTripDataEraser eraser = HiveTripDataEraser(
          archive: box,
          corrections: other,
          narratives: other,
        );
        await store.save('j1', const FixStats(total: 1));
        await store.save('j2', const FixStats(total: 2));

        await eraser.erase('j1');
        expect(store.read('j1'), isNull);

        final int removed = await eraser.eraseOrphans(<String>{});
        expect(removed, 1);
        expect(store.read('j2'), isNull);
      },
    );
  });

  group('JourneyBloc đếm vị trí hệ điều hành gửi tới', () {
    late MockTracker tracker;
    late MockStart start;
    late MockRecord record;
    final Journey active = Journey(
      id: 'j1',
      name: 'n',
      startedAt: DateTime.utc(2026, 10, 26),
    );

    setUpAll(() {
      registerFallbackValue(const StartJourneyParams());
      registerFallbackValue(
        RecordTrackPointParams(journeyId: 'j1', point: fix(0)),
      );
    });

    setUp(() {
      tracker = MockTracker();
      start = MockStart();
      record = MockRecord();
      when(() => tracker.prepare()).thenAnswer((_) async {});
      when(() => tracker.positions())
          .thenAnswer((_) => const Stream<TrackPoint>.empty());
      when(() => start(any()))
          .thenAnswer((_) async => Right<Failure, Journey>(active));
      // Được nhận khi sai số tốt và vĩ độ khác 0; vĩ độ 0 giả lập bị loại vì lý do khác.
      when(() => record(any())).thenAnswer((Invocation i) async {
        final TrackPoint p =
            (i.positionalArguments.first as RecordTrackPointParams).point;
        return Right<Failure, bool>(
          p.accuracyM <= 30 && p.position.latitude != 0,
        );
      });
    });

    test('mỗi 10 vị trí lưu một lần, đủ các bộ đếm', () async {
      final List<FixStats> saved = <FixStats>[];
      final JourneyBloc bloc = JourneyBloc(
        tracker: tracker,
        startJourney: start,
        recordTrackPoint: record,
        finishJourney: MockFinish(),
        discardJourney: MockDiscard(),
        getActiveJourney: MockGetActive(),
        getActiveTrack: MockGetTrack(),
        onFixStats: (String id, FixStats s) async => saved.add(s),
      );
      bloc.add(const JourneyStartRequested());
      await pumpEventQueue();

      // 7 nhận, 2 sai số 50 m, 1 bị loại vì lý do khác; có một khoảng im lặng 31 giây.
      final List<TrackPoint> points = <TrackPoint>[
        for (int i = 0; i < 5; i++) fix(i),
        fix(35, accuracy: 50),
        fix(36, accuracy: 50),
        fix(37, lat: 0),
        fix(38),
        fix(39),
      ];
      for (final TrackPoint p in points) {
        bloc.add(JourneyPointReceived('j1', p));
      }
      await pumpEventQueue();

      expect(saved, hasLength(1));
      final FixStats s = saved.single;
      expect(s.total, 10);
      expect(s.accepted, 7);
      expect(s.rejectedByAccuracy, 2);
      expect(s.rejectedOther, 1);
      expect(s.maxRejectedAccuracyM, 50);
      expect(s.longestSilenceMs, 31000);
      await bloc.close();
    });

    test('lưu thống kê lỗi: không ảnh hưởng việc ghi hành trình', () async {
      final JourneyBloc bloc = JourneyBloc(
        tracker: tracker,
        startJourney: start,
        recordTrackPoint: record,
        finishJourney: MockFinish(),
        discardJourney: MockDiscard(),
        getActiveJourney: MockGetActive(),
        getActiveTrack: MockGetTrack(),
        onFixStats: (String id, FixStats s) async =>
            throw StateError('ổ đĩa đầy'),
      );
      bloc.add(const JourneyStartRequested());
      await pumpEventQueue();

      for (int i = 0; i < 10; i++) {
        bloc.add(JourneyPointReceived('j1', fix(i)));
      }
      await pumpEventQueue();

      expect(bloc.state.isRecording, isTrue);
      expect(bloc.state.pointCount, 10);
      await bloc.close();
    });
  });
}
