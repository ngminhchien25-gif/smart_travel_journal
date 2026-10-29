// test/features/journey/journey_bloc_mode_label_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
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

class MockTracker extends Mock implements LocationTracker {}

class MockStart extends Mock implements StartJourney {}

class MockRecord extends Mock implements RecordTrackPoint {}

class MockFinish extends Mock implements FinishJourney {}

class MockDiscard extends Mock implements DiscardJourney {}

class MockGetActive extends Mock implements GetActiveJourney {}

class MockGetTrack extends Mock implements GetActiveTrack {}

final Journey active = Journey(id: 'j1', name: 'n', startedAt: DateTime.utc(2026, 10, 26));

void main() {
  late MockTracker tracker;
  late MockStart start;
  late MockGetActive getActive;
  late MockGetTrack getTrack;
  late List<(String, int, String)> saved;

  setUpAll(() {
    registerFallbackValue(const StartJourneyParams());
    registerFallbackValue(const NoJourneyParams());
  });

  setUp(() {
    tracker = MockTracker();
    start = MockStart();
    getActive = MockGetActive();
    getTrack = MockGetTrack();
    saved = <(String, int, String)>[];

    when(() => tracker.prepare()).thenAnswer((_) async {});
    when(() => tracker.positions()).thenAnswer((_) => const Stream<TrackPoint>.empty());
    when(() => start(any()))
        .thenAnswer((_) async => Right<Failure, Journey>(active));
  });

  JourneyBloc build({
    Future<void> Function(String, int, String)? onModeLabel,
    Future<String?> Function(String)? readModeLabel,
  }) =>
      JourneyBloc(
        tracker: tracker,
        startJourney: start,
        recordTrackPoint: MockRecord(),
        finishJourney: MockFinish(),
        discardJourney: MockDiscard(),
        getActiveJourney: getActive,
        getActiveTrack: getTrack,
        onModeLabel: onModeLabel,
        readModeLabel: readModeLabel,
      );

  test('đang ghi: chọn phương tiện thì lưu nhãn kèm thời điểm và đổi state', () async {
    final JourneyBloc bloc = build(
      onModeLabel: (String id, int t, String m) async => saved.add((id, t, m)),
    );
    bloc.add(const JourneyStartRequested());
    await pumpEventQueue();

    bloc.add(const JourneyModeSelected('walk'));
    await pumpEventQueue();

    expect(saved, hasLength(1));
    expect(saved.single.$1, 'j1');
    expect(saved.single.$3, 'walk');
    expect(saved.single.$2, greaterThan(0));
    expect(bloc.state.modeLabel, 'walk');
    await bloc.close();
  });

  test('chưa ghi: chọn phương tiện bị bỏ qua', () async {
    final JourneyBloc bloc = build(
      onModeLabel: (String id, int t, String m) async => saved.add((id, t, m)),
    );

    bloc.add(const JourneyModeSelected('walk'));
    await pumpEventQueue();

    expect(saved, isEmpty);
    expect(bloc.state.modeLabel, isNull);
    await bloc.close();
  });

  test('lưu nhãn lỗi: vẫn đổi nhãn trên giao diện, không làm hỏng việc ghi', () async {
    final JourneyBloc bloc = build(
      onModeLabel: (String id, int t, String m) async => throw StateError('ổ đĩa đầy'),
    );
    bloc.add(const JourneyStartRequested());
    await pumpEventQueue();

    bloc.add(const JourneyModeSelected('bus'));
    await pumpEventQueue();

    expect(bloc.state.modeLabel, 'bus');
    expect(bloc.state.isRecording, isTrue);
    await bloc.close();
  });

  test('mở lại app giữa lúc ghi: khôi phục nhãn đã chọn', () async {
    when(() => getActive(any()))
        .thenAnswer((_) async => Right<Failure, Journey?>(active));
    when(() => getTrack(any()))
        .thenAnswer((_) async => const Right<Failure, List<TrackPoint>>(<TrackPoint>[]));
    final JourneyBloc bloc = build(readModeLabel: (String id) async => 'bus');

    bloc.add(const JourneyRestoreRequested());
    await pumpEventQueue();

    expect(bloc.state.isRecording, isTrue);
    expect(bloc.state.modeLabel, 'bus');
    await bloc.close();
  });
}