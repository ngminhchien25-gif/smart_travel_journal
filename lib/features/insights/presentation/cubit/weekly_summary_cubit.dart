import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/utils/either_x.dart';
import '../../../journey/domain/entities/journey.dart';
import '../../../journey/domain/entities/track_point.dart';
import '../../../journey/domain/usecases/get_journeys.dart';
import '../../domain/mode_classifier.dart';
import '../../domain/period_stats.dart';
import '../../domain/stay_namer.dart';
import '../../domain/trip_analysis.dart';
import '../../domain/trip_archive.dart';
import '../../domain/trip_correction.dart';
import 'weekly_summary_state.dart';

class WeeklySummaryCubit extends Cubit<WeeklySummaryState> {
  WeeklySummaryCubit({
    required GetJourneys getJourneys,
    required TripArchive archive,
    required TripCorrectionStore corrections,
    required ModeClassifier classifier,
    required Future<NamedPlace?> Function(LatLng position) nameOf,
    DateTime Function()? clock,
  }) : _getJourneys = getJourneys,
       _archive = archive,
       _corrections = corrections,
       _classifier = classifier,
       _nameOf = nameOf,
       _clock = clock ?? DateTime.now,
       super(const WeeklySummaryState());

  static const int namedPlaceCount = 5;

  final GetJourneys _getJourneys;
  final TripArchive _archive;
  final TripCorrectionStore _corrections;
  final ModeClassifier _classifier;
  final Future<NamedPlace?> Function(LatLng position) _nameOf;
  final DateTime Function() _clock;

  List<AnalyzedTrip>? _trips;
  int _run = 0;

  @visibleForTesting
  void seed(WeeklySummaryState s) => emit(s);

  Future<void> load() async {
    final int id = ++_run;
    emit(
      state.copyWith(status: WeeklySummaryStatus.loading, clearMessage: true),
    );

    final List<Journey>? journeys = (await _getJourneys(
      const NoJourneyParams(),
    )).rightOrNull;
    if (isClosed || id != _run) return;
    if (journeys == null) {
      emit(
        state.copyWith(
          status: WeeklySummaryStatus.failure,
          message: 'Không đọc được danh sách hành trình.',
        ),
      );
      return;
    }

    final List<AnalyzedTrip> analyzed = <AnalyzedTrip>[];
    int withoutData = 0;
    for (final Journey j in journeys) {
      final List<TrackPoint>? raw = _archive.readRaw(j.id);
      if (raw == null || raw.length < 2) {
        withoutData++;
        continue;
      }
      final List<TripSegment> segments = analyzeTrip(
        raw,
        _classifier,
        startedAt: j.startedAt,
        endedAt: j.endedAt,
      );
      if (segments.isEmpty) continue;
      analyzed.add(
        AnalyzedTrip(
          journeyId: j.id,
          startedAt: j.startedAt,
          segments: segments,
          corrections: _corrections.read(j.id),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      if (isClosed || id != _run) return;
    }

    _trips = analyzed;
    emit(state.copyWith(tripsWithoutData: withoutData));
    _publish();
    await _nameTopPlaces(id);
  }

  Future<void> setPeriod(StatsPeriod period) async {
    if (period == state.period) return;
    emit(state.copyWith(period: period));
    if (_trips == null) return;
    final int id = ++_run;
    _publish();
    await _nameTopPlaces(id);
  }

  void _publish() {
    final List<AnalyzedTrip>? trips = _trips;
    if (trips == null) return;
    final ({DateTime? from, DateTime? to}) range = periodRange(
      state.period,
      _clock().toLocal(),
    );
    emit(
      state.copyWith(
        status: WeeklySummaryStatus.ready,
        stats: computePeriodStats(trips, from: range.from, to: range.to),
      ),
    );
  }

  Future<void> _nameTopPlaces(int id) async {
    for (final PlaceCluster c in state.stats.places.take(namedPlaceCount)) {
      if (state.names.containsKey(c.center)) continue;
      NamedPlace? place;
      try {
        place = await _nameOf(c.center);
      } on Object {
        place = null;
      }
      if (isClosed || id != _run) return;
      if (place != null) {
        emit(
          state.copyWith(
            names: <LatLng, NamedPlace>{...state.names, c.center: place},
          ),
        );
      }
    }
  }
}
