import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../journey/domain/entities/journey.dart';
import '../../../journey/domain/entities/track_point.dart';
import '../../domain/mode_classifier.dart';
import '../../domain/stay_namer.dart';
import '../../domain/trip_analysis.dart';
import '../../domain/trip_archive.dart';
import '../../domain/trip_correction.dart';
import 'trip_diary_state.dart';

class TripDiaryCubit extends Cubit<TripDiaryState> {
  TripDiaryCubit({
    required TripArchive archive,
    required TripCorrectionStore corrections,
    required StayNamer namer,
    required ModeClassifier classifier,
  })  : _archive = archive,
        _corrections = corrections,
        _namer = namer,
        _classifier = classifier,
        super(const TripDiaryState());

  final TripArchive _archive;
  final TripCorrectionStore _corrections;
  final StayNamer _namer;
  final ModeClassifier _classifier;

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
      if (isClosed || _journeyId != journey.id) return;
      if (place != null) {
        emit(state.copyWith(
          places: <int, NamedPlace>{...state.places, s.startMs: place},
        ));
      }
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
}