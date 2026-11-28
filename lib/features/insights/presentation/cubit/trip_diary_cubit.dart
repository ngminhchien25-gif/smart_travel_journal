import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/utils/either_x.dart';
import '../../../journey/domain/entities/journey.dart';
import '../../../journey/domain/entities/track_point.dart';
import '../../domain/mode_classifier.dart';
import '../../domain/stay_namer.dart';
import '../../domain/trip_analysis.dart';
import '../../domain/trip_archive.dart';
import '../../domain/trip_correction.dart';
import '../../domain/trip_narrative.dart';
import 'trip_diary_state.dart';

class TripDiaryCubit extends Cubit<TripDiaryState> {
  TripDiaryCubit({
    required TripArchive archive,
    required TripCorrectionStore corrections,
    required StayNamer namer,
    required ModeClassifier classifier,
    TripNarrator? narrator,
    TripNarrativeStore? narratives,
    void Function(String placeId, DateTime startedAt, Duration stayed)? onStayAtPlace,
  })  : _archive = archive,
        _corrections = corrections,
        _namer = namer,
        _classifier = classifier,
        _narrator = narrator,
        _narratives = narratives,
        _onStayAtPlace = onStayAtPlace,
        super(const TripDiaryState());

  final TripArchive _archive;
  final TripCorrectionStore _corrections;
  final StayNamer _namer;
  final ModeClassifier _classifier;
  final TripNarrator? _narrator;
  final TripNarrativeStore? _narratives;

  /// Báo một điểm dừng đã gắn địa điểm OSM (để ghi lượt "ghé"). Điểm dừng chỉ có ghi chú thì không báo.
  final void Function(String placeId, DateTime startedAt, Duration stayed)? _onStayAtPlace;

  String? _journeyId;

  Future<void> load(Journey journey) async {
    _journeyId = journey.id;
    emit(const TripDiaryState());

    final List<TrackPoint>? raw = _archive.readRaw(journey.id);
    if (raw == null || raw.length < 2) {
      emit(const TripDiaryState(
        status: TripDiaryStatus.unavailable,
        message: 'Chuyến này được ghi trước khi có dữ liệu GPS đầy đủ '
            'nên chưa thể phân tích tự động.',
      ));
      return;
    }

    final List<TripSegment> segments = analyzeTrip(
      raw,
      _classifier,
      startedAt: journey.startedAt,
      endedAt: journey.endedAt,
    );
    if (segments.isEmpty) {
      emit(const TripDiaryState(
        status: TripDiaryStatus.unavailable,
        message: 'Chuyến quá ngắn để phân tích.',
      ));
      return;
    }

    emit(TripDiaryState(
      status: TripDiaryStatus.ready,
      segments: segments,
      corrections: _corrections.read(journey.id),
    ));

    for (final TripSegment s in segments) {
      if (s is! TripStay) continue;
      final NamedPlace? place = await _namer.resolve(s.position);
      if (place != null) _reportVisit(place, s);
      if (isClosed || _journeyId != journey.id) return;
      if (place != null) {
        emit(state.copyWith(
          places: <int, NamedPlace>{...state.places, s.startMs: place},
        ));
      }
    }
  }

  void _reportVisit(NamedPlace place, TripStay stay) {
    final void Function(String, DateTime, Duration)? callback = _onStayAtPlace;
    final String? id = place.id;
    if (callback == null || place.fromNote || id == null) return;
    try {
      callback(
        id,
        DateTime.fromMillisecondsSinceEpoch(stay.startMs, isUtc: true),
        stay.duration,
      );
    } on Object {
      // ghi lượt ghé chỉ là phần phụ, không được làm hỏng nhật ký
    }
  }

  Future<void> correct(TripLeg leg, String mode) async {
    final String? id = _journeyId;
    if (id == null) return;
    final TripCorrection c = TripCorrection(leg.startMs, leg.endMs, mode);
    try {
      await _corrections.save(id, c);
    } on Object {
    }
    if (isClosed) return;
    emit(state.copyWith(
      corrections: <TripCorrection>[...state.corrections, c],
    ));
  }

  Future<void> narrate({bool force = false}) async {
    final String? id = _journeyId;
    if (id == null || state.status != TripDiaryStatus.ready) return;
    if (state.narrativeStatus == NarrativeStatus.loading) return;

    final DiaryRequest? request = buildDiaryRequest(
      segments: state.segments,
      places: state.places,
      corrections: state.corrections,
    );
    if (request == null) return;

    if (!force) {
      final StoredNarrative? cached = _narratives?.read(id);
      if (cached != null && cached.fingerprint == request.fingerprint) {
        emit(state.copyWith(
          narrative: cached.narrative,
          narrativeStatus: NarrativeStatus.ready,
          clearNarrativeNote: true,
        ));
        return;
      }
    }

    final TripNarrator? narrator = _narrator;
    if (narrator == null) {
      emit(state.copyWith(
        narrative: templateNarrative(request),
        narrativeStatus: NarrativeStatus.ready,
        clearNarrativeNote: true,
      ));
      return;
    }

    emit(state.copyWith(
      narrativeStatus: NarrativeStatus.loading,
      clearNarrativeNote: true,
    ));
    final Either<Failure, TripNarrative> result = await narrator.narrate(request);
    if (isClosed || _journeyId != id) return;

    final TripNarrative? ai = result.rightOrNull;
    if (ai == null) {
      emit(state.copyWith(
        narrative: templateNarrative(request),
        narrativeStatus: NarrativeStatus.ready,
        narrativeNote: 'Chưa gọi được AI (${result.leftOrNull?.message}). '
            'Đang dùng bản tóm tắt tự động.',
      ));
      return;
    }

    try {
      await _narratives?.save(id, StoredNarrative(request.fingerprint, ai));
    } on Object {
    }
    if (isClosed || _journeyId != id) return;
    emit(state.copyWith(
      narrative: ai,
      narrativeStatus: NarrativeStatus.ready,
      clearNarrativeNote: true,
    ));
  }
}