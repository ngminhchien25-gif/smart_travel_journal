import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../../../insights/domain/fix_stats.dart';
import '../../domain/gps_point_filter.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/geo/geo_utils.dart';
import '../../../../core/geo/track_utils.dart';
import '../../../../core/utils/either_x.dart';
import '../../domain/entities/journey.dart';
import '../../domain/entities/track_point.dart';
import '../../domain/services/location_tracker.dart';
import '../../domain/usecases/discard_journey.dart';
import '../../domain/usecases/finish_journey.dart';
import '../../domain/usecases/get_active_track.dart';
import '../../domain/usecases/get_journeys.dart';
import '../../domain/usecases/record_track_point.dart';
import '../../domain/usecases/start_journey.dart';
import 'journey_event.dart';
import 'journey_state.dart';

class JourneyBloc extends Bloc<JourneyEvent, JourneyState> {
  JourneyBloc({
    required LocationTracker tracker,
    required StartJourney startJourney,
    required RecordTrackPoint recordTrackPoint,
    required FinishJourney finishJourney,
    required DiscardJourney discardJourney,
    required GetActiveJourney getActiveJourney,
    required GetActiveTrack getActiveTrack,
    Future<void> Function(String journeyId, int timestampMs, String mode)?
    onModeLabel,
    Future<String?> Function(String journeyId)? readModeLabel,
    Future<void> Function(String journeyId, FixStats stats)? onFixStats,
  }) : _onFixStats = onFixStats,
       _onModeLabel = onModeLabel,
       _readModeLabel = readModeLabel,
       _tracker = tracker,
       _startJourney = startJourney,
       _recordTrackPoint = recordTrackPoint,
       _finishJourney = finishJourney,
       _discardJourney = discardJourney,
       _getActiveJourney = getActiveJourney,
       _getActiveTrack = getActiveTrack,
       super(const JourneyState()) {
    on<JourneyRestoreRequested>(_onRestore);
    on<JourneyStartRequested>(_onStart);
    on<JourneyStopRequested>(_onStop);
    on<JourneyPointReceived>(_onPoint, transformer: sequential());
    on<JourneyTrackingFailed>(_onTrackingFailed);
    on<JourneyModeSelected>(_onModeSelected);
  }

  final LocationTracker _tracker;
  final StartJourney _startJourney;
  final RecordTrackPoint _recordTrackPoint;
  final FinishJourney _finishJourney;
  final DiscardJourney _discardJourney;
  final GetActiveJourney _getActiveJourney;
  final GetActiveTrack _getActiveTrack;

  final Future<void> Function(String journeyId, int timestampMs, String mode)?
  _onModeLabel;

  final Future<String?> Function(String journeyId)? _readModeLabel;

  /// Lưu thống kê vị trí hệ điều hành gửi tới (để chẩn đoán mất GPS). Null: không lưu.
  final Future<void> Function(String journeyId, FixStats stats)? _onFixStats;
  FixStats _fix = const FixStats();
  String? _fixJourneyId;

  StreamSubscription<TrackPoint>? _subscription;

  void _subscribe(String journeyId) {
    _subscription?.cancel();
    _subscription = _tracker.positions().listen(
      (TrackPoint p) => add(JourneyPointReceived(journeyId, p)),
      onError: (Object e) => add(
        JourneyTrackingFailed(
          e is LocationTrackingException ? e.message : 'Lỗi định vị: $e',
        ),
      ),
    );
  }

  Future<void> _unsubscribe() async {
    final StreamSubscription<TrackPoint>? s = _subscription;
    _subscription = null;
    await s?.cancel();
  }

  Future<void> _onRestore(
    JourneyRestoreRequested event,
    Emitter<JourneyState> emit,
  ) async {
    if (state.status != JourneyStatus.idle) return;

    final Journey? active = (await _getActiveJourney(const NoJourneyParams()))
        .rightOrNull;
    if (active == null) return;

    final List<TrackPoint> points =
        (await _getActiveTrack(active.id)).rightOrNull ?? <TrackPoint>[];
    final List<LatLng> path = points.map((TrackPoint p) => p.position).toList();

    final String? mode = await _readModeLabel?.call(active.id);
    emit(
      JourneyState(
        status: JourneyStatus.recording,
        journey: active,
        path: path,
        distanceM: trackLengthM(path),
        pointCount: points.length,
        modeLabel: mode,
      ),
    );
    _subscribe(active.id);
  }

  Future<void> _onStart(
    JourneyStartRequested event,
    Emitter<JourneyState> emit,
  ) async {
    if (state.status != JourneyStatus.idle) return;
    emit(const JourneyState(status: JourneyStatus.starting));

    await _tracker.prepare();
    final result = await _startJourney(StartJourneyParams(name: event.name));

    final Journey? journey = result.rightOrNull;
    if (journey == null) {
      emit(JourneyState(errorMessage: result.leftOrNull?.message));
      return;
    }
    emit(JourneyState(status: JourneyStatus.recording, journey: journey));
    _subscribe(journey.id);
  }

  Future<void> _onPoint(
    JourneyPointReceived event,
    Emitter<JourneyState> emit,
  ) async {
    if (!state.isRecording || state.journey?.id != event.journeyId) return;

    final result = await _recordTrackPoint(
      RecordTrackPointParams(journeyId: event.journeyId, point: event.point),
    );

    _countFix(
      event.journeyId,
      event.point,
      accepted: result.rightOrNull == true,
    );

    final Failure? failure = result.leftOrNull;
    if (failure != null) {
      emit(state.copyWith(errorMessage: failure.message));
      return;
    }
    if (result.rightOrNull != true) return;

    final LatLng p = event.point.position;
    final double step = state.path.isEmpty ? 0 : haversineM(state.path.last, p);
    emit(
      state.copyWith(
        path: <LatLng>[...state.path, p],
        distanceM: state.distanceM + step,
        pointCount: state.pointCount + 1,
        clearError: true,
      ),
    );
  }

  Future<void> _onStop(
    JourneyStopRequested event,
    Emitter<JourneyState> emit,
  ) async {
    final Journey? journey = state.journey;
    if (!state.isRecording || journey == null) return;

    await _unsubscribe();
    _persistFix(journey.id);
    emit(state.copyWith(status: JourneyStatus.stopping, clearError: true));

    final result = await _finishJourney(
      FinishJourneyParams(journeyId: journey.id),
    );
    final Journey? finished = result.rightOrNull;
    if (finished != null) {
      emit(JourneyState(lastFinished: finished));
      return;
    }

    final Failure failure = result.leftOrNull!;
    if (failure is ValidationFailure) {
      await _discardJourney(journey.id);
      emit(JourneyState(errorMessage: failure.message));
    } else {
      emit(
        state.copyWith(
          status: JourneyStatus.recording,
          errorMessage: failure.message,
        ),
      );
      _subscribe(journey.id);
    }
  }

  Future<void> _onModeSelected(
    JourneyModeSelected event,
    Emitter<JourneyState> emit,
  ) async {
    final Journey? journey = state.journey;
    if (!state.isRecording || journey == null) return;

    try {
      await _onModeLabel?.call(
        journey.id,
        DateTime.now().toUtc().millisecondsSinceEpoch,
        event.mode,
      );
    } on Object {
      // bỏ qua
    }
    emit(state.copyWith(modeLabel: event.mode));
  }

  void _countFix(String journeyId, TrackPoint p, {required bool accepted}) {
    if (_fixJourneyId != journeyId) {
      _fixJourneyId = journeyId;
      _fix = const FixStats();
    }
    _fix = _fix.add(
      timeMs: p.timestamp.millisecondsSinceEpoch,
      accuracyM: p.accuracyM,
      isAccepted: accepted,
      accuracyLimitM: kDefaultMaxAccuracyM,
    );
    if (_fix.total % 10 == 0) _persistFix(journeyId);
  }

  void _persistFix(String journeyId) {
    final Future<void> Function(String, FixStats)? save = _onFixStats;
    if (save == null || _fixJourneyId != journeyId) return;
    unawaited(save(journeyId, _fix).catchError((Object _) {}));
  }

  void _onTrackingFailed(
    JourneyTrackingFailed event,
    Emitter<JourneyState> emit,
  ) {
    emit(state.copyWith(errorMessage: event.message));
  }

  @override
  Future<void> close() async {
    await _unsubscribe();
    return super.close();
  }
}
