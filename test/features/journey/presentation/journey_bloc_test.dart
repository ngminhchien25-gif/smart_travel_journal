import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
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
import 'package:smart_travel_journal/features/journey/presentation/bloc/journey_state.dart';

class MockStartJourney extends Mock implements StartJourney {}
class MockRecordTrackPoint extends Mock implements RecordTrackPoint {}
class MockFinishJourney extends Mock implements FinishJourney {}
class MockDiscardJourney extends Mock implements DiscardJourney {}
class MockGetActiveJourney extends Mock implements GetActiveJourney {}
class MockGetActiveTrack extends Mock implements GetActiveTrack {}

class FakeTracker implements LocationTracker {
  final StreamController<TrackPoint> controller =
      StreamController<TrackPoint>.broadcast();
  int prepareCalls = 0;

  bool get isListening => controller.hasListener;

  @override
  Future<void> prepare() async => prepareCalls++;

  @override
  Stream<TrackPoint> positions() => controller.stream;
}

final DateTime _t0 = DateTime.utc(2026, 10, 5, 8);

TrackPoint tp(double lat, double lng, {int sec = 0}) => TrackPoint(
      position: LatLng(lat, lng),
      accuracyM: 5,
      timestamp: _t0.add(Duration(seconds: sec)),
    );

Journey activeJourney([String id = 'j1']) =>
    Journey(id: id, name: 'Đi chơi', startedAt: _t0);

void main() {
  late FakeTracker tracker;
  late MockStartJourney start;
  late MockRecordTrackPoint record;
  late MockFinishJourney finish;
  late MockDiscardJourney discard;
  late MockGetActiveJourney getActive;
  late MockGetActiveTrack getTrack;
  late JourneyBloc bloc;

  setUpAll(() {
    registerFallbackValue(const StartJourneyParams());
    registerFallbackValue(RecordTrackPointParams(journeyId: 'x', point: tp(0, 0)));
    registerFallbackValue(const FinishJourneyParams(journeyId: 'x'));
    registerFallbackValue(const NoJourneyParams());
  });

  setUp(() {
    tracker = FakeTracker();
    start = MockStartJourney();
    record = MockRecordTrackPoint();
    finish = MockFinishJourney();
    discard = MockDiscardJourney();
    getActive = MockGetActiveJourney();
    getTrack = MockGetActiveTrack();

    when(() => getActive(any())).thenAnswer(
        (_) async => const Right<Failure, Journey?>(null));
    when(() => discard(any()))
        .thenAnswer((_) async => const Right<Failure, Unit>(unit));

    bloc = JourneyBloc(
      tracker: tracker,
      startJourney: start,
      recordTrackPoint: record,
      finishJourney: finish,
      discardJourney: discard,
      getActiveJourney: getActive,
      getActiveTrack: getTrack,
    );
  });

  tearDown(() => bloc.close());

  Future<void> settle() => pumpEventQueue();

  Future<void> startRecording() async {
    when(() => start(any())).thenAnswer(
        (_) async => Right<Failure, Journey>(activeJourney()));
    bloc.add(const JourneyStartRequested());
    await settle();
  }

  group('khôi phục', () {
    test('không có hành trình dở: giữ trạng thái rảnh, không nghe GPS', () async {
      bloc.add(const JourneyRestoreRequested());
      await settle();

      expect(bloc.state.status, JourneyStatus.idle);
      expect(tracker.isListening, isFalse);
    });

    test('có hành trình dở: nạp lại đường, quãng đường và tiếp tục ghi', () async {
      when(() => getActive(any())).thenAnswer(
          (_) async => Right<Failure, Journey?>(activeJourney()));
      when(() => getTrack(any())).thenAnswer((_) async =>
          Right<Failure, List<TrackPoint>>(
              <TrackPoint>[tp(0, 0), tp(0.001, 0, sec: 60)]));

      bloc.add(const JourneyRestoreRequested());
      await settle();

      expect(bloc.state.status, JourneyStatus.recording);
      expect(bloc.state.pointCount, 2);
      expect(bloc.state.path, hasLength(2));
      expect(bloc.state.distanceM, closeTo(111.2, 1));
      expect(tracker.isListening, isTrue);
    });
  });

  group('bắt đầu', () {
    test('thành công: gọi prepare, chuyển sang ghi, bắt đầu nghe GPS', () async {
      await startRecording();

      expect(tracker.prepareCalls, 1);
      expect(bloc.state.status, JourneyStatus.recording);
      expect(bloc.state.journey!.id, 'j1');
      expect(tracker.isListening, isTrue);
    });

    test('thất bại: về rảnh, báo lỗi, không nghe GPS', () async {
      when(() => start(any())).thenAnswer((_) async =>
          const Left<Failure, Journey>(ValidationFailure('Đang có một hành trình được ghi')));

      bloc.add(const JourneyStartRequested());
      await settle();

      expect(bloc.state.status, JourneyStatus.idle);
      expect(bloc.state.errorMessage, 'Đang có một hành trình được ghi');
      expect(tracker.isListening, isFalse);
    });

    test('đang ghi: bỏ qua yêu cầu bắt đầu thứ hai', () async {
      await startRecording();
      bloc.add(const JourneyStartRequested());
      await settle();

      verify(() => start(any())).called(1);
    });
  });

  group('nhận điểm GPS', () {
    test('điểm được nhận: cập nhật đường, quãng đường, số điểm', () async {
      await startRecording();
      when(() => record(any()))
          .thenAnswer((_) async => const Right<Failure, bool>(true));

      tracker.controller.add(tp(0, 0));
      await settle();
      tracker.controller.add(tp(0.001, 0, sec: 60));
      await settle();

      expect(bloc.state.pointCount, 2);
      expect(bloc.state.path, hasLength(2));
      expect(bloc.state.distanceM, closeTo(111.2, 1));
    });

    test('điểm bị bộ lọc loại: trạng thái không đổi, không báo lỗi', () async {
      await startRecording();
      when(() => record(any()))
          .thenAnswer((_) async => const Right<Failure, bool>(false));

      tracker.controller.add(tp(0, 0));
      await settle();

      expect(bloc.state.pointCount, 0);
      expect(bloc.state.path, isEmpty);
      expect(bloc.state.errorMessage, isNull);
    });

    test('ghi điểm lỗi: báo lỗi nhưng vẫn đang ghi', () async {
      await startRecording();
      when(() => record(any())).thenAnswer((_) async =>
          const Left<Failure, bool>(CacheFailure('Không ghi được điểm GPS')));

      tracker.controller.add(tp(0, 0));
      await settle();

      expect(bloc.state.status, JourneyStatus.recording);
      expect(bloc.state.errorMessage, 'Không ghi được điểm GPS');
    });

    test('luồng GPS báo lỗi (mất quyền): báo lỗi, giữ hành trình', () async {
      await startRecording();

      tracker.controller
          .addError(const LocationTrackingException('Chưa được cấp quyền vị trí'));
      await settle();

      expect(bloc.state.status, JourneyStatus.recording);
      expect(bloc.state.errorMessage, 'Chưa được cấp quyền vị trí');
    });
  });

  group('kết thúc', () {
    test('thành công: về rảnh, giữ hành trình vừa lưu, ngừng nghe GPS', () async {
      await startRecording();
      final Journey saved = activeJourney().copyWith(
        endedAt: _t0.add(const Duration(minutes: 5)),
        distanceM: 111.2,
      );
      when(() => finish(any()))
          .thenAnswer((_) async => Right<Failure, Journey>(saved));

      bloc.add(const JourneyStopRequested());
      await settle();

      expect(bloc.state.status, JourneyStatus.idle);
      expect(bloc.state.lastFinished, saved);
      expect(tracker.isListening, isFalse);
      verifyNever(() => discard(any()));
    });

    test('quá ngắn (ValidationFailure): hủy hẳn hành trình và báo lỗi', () async {
      await startRecording();
      when(() => finish(any())).thenAnswer((_) async =>
          const Left<Failure, Journey>(ValidationFailure('Hành trình quá ngắn để lưu')));

      bloc.add(const JourneyStopRequested());
      await settle();

      verify(() => discard('j1')).called(1);
      expect(bloc.state.status, JourneyStatus.idle);
      expect(bloc.state.errorMessage, 'Hành trình quá ngắn để lưu');
      expect(tracker.isListening, isFalse);
    });

    test('lỗi lưu (CacheFailure): giữ hành trình, ghi tiếp, không hủy', () async {
      await startRecording();
      when(() => finish(any())).thenAnswer((_) async =>
          const Left<Failure, Journey>(CacheFailure('Không lưu được hành trình')));

      bloc.add(const JourneyStopRequested());
      await settle();

      expect(bloc.state.status, JourneyStatus.recording);
      expect(bloc.state.errorMessage, 'Không lưu được hành trình');
      expect(tracker.isListening, isTrue);
      verifyNever(() => discard(any()));
    });

    test('chưa ghi mà bấm kết thúc: bỏ qua', () async {
      bloc.add(const JourneyStopRequested());
      await settle();

      verifyNever(() => finish(any()));
      expect(bloc.state.status, JourneyStatus.idle);
    });
  });
}