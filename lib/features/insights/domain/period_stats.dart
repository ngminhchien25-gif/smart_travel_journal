import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/geo_utils.dart';
import 'trip_analysis.dart';
import 'trip_correction.dart';

enum StatsPeriod { days7, days30, all }

({DateTime? from, DateTime? to}) periodRange(StatsPeriod period, DateTime now) {
  if (period == StatsPeriod.all) return (from: null, to: null);
  final DateTime to = DateTime(now.year, now.month, now.day + 1);
  final int days = period == StatsPeriod.days7 ? 7 : 30;
  return (from: DateTime(to.year, to.month, to.day - days), to: to);
}

const double kPlaceClusterRadiusM = 100;

class AnalyzedTrip extends Equatable {
  const AnalyzedTrip({
    required this.journeyId,
    required this.startedAt,
    required this.segments,
    this.corrections = const <TripCorrection>[],
  });

  final String journeyId;
  final DateTime startedAt;
  final List<TripSegment> segments;
  final List<TripCorrection> corrections;

  @override
  List<Object?> get props => <Object?>[
    journeyId,
    startedAt,
    segments,
    corrections,
  ];
}

class PlaceCluster extends Equatable {
  const PlaceCluster({
    required this.center,
    required this.visits,
    required this.totalTime,
    required this.lastVisitMs,
  });

  final LatLng center;
  final int visits;
  final Duration totalTime;
  final int lastVisitMs;

  @override
  List<Object?> get props => <Object?>[center, visits, totalTime, lastVisitMs];
}

class PeriodStats extends Equatable {
  const PeriodStats({
    this.tripCount = 0,
    this.distanceByMode = const <String, double>{},
    this.distanceByDay = const <DateTime, double>{},
    this.movingTime = Duration.zero,
    this.stayTime = Duration.zero,
    this.gapTime = Duration.zero,
    this.stayCount = 0,
    this.places = const <PlaceCluster>[],
  });

  final int tripCount;
  final Map<String, double> distanceByMode;

  final Map<DateTime, double> distanceByDay;
  final Duration movingTime;
  final Duration stayTime;

  final Duration gapTime;
  final int stayCount;

  final List<PlaceCluster> places;

  double get totalDistanceM =>
      distanceByMode.values.fold<double>(0, (double a, double b) => a + b);

  @override
  List<Object?> get props => <Object?>[
    tripCount,
    distanceByMode,
    distanceByDay,
    movingTime,
    stayTime,
    gapTime,
    stayCount,
    places,
  ];
}

class _Acc {
  _Acc(this.center, this.weight, this.totalMs, this.lastMs) : visits = 1;

  LatLng center;
  double weight;
  int visits;
  int totalMs;
  int lastMs;

  void add(LatLng p, double w, int ms, int endMs) {
    center = LatLng(
      (center.latitude * weight + p.latitude * w) / (weight + w),
      (center.longitude * weight + p.longitude * w) / (weight + w),
    );
    weight += w;
    visits++;
    totalMs += ms;
    if (endMs > lastMs) lastMs = endMs;
  }
}

PeriodStats computePeriodStats(
  List<AnalyzedTrip> trips, {
  DateTime? from,
  DateTime? to,
}) {
  final Map<String, double> byMode = <String, double>{};
  final Map<DateTime, double> byDay = <DateTime, double>{};
  final List<TripStay> stays = <TripStay>[];
  int movingMs = 0;
  int stayMs = 0;
  int gapMs = 0;
  int count = 0;

  for (final AnalyzedTrip t in trips) {
    if (from != null && t.startedAt.isBefore(from)) continue;
    if (to != null && !t.startedAt.isBefore(to)) continue;
    count++;
    for (final TripSegment s in t.segments) {
      switch (s) {
        case TripLeg():
          final String mode = effectiveMode(s, t.corrections);
          byMode[mode] = (byMode[mode] ?? 0) + s.distanceM;
          final DateTime d = DateTime.fromMillisecondsSinceEpoch(
            s.startMs,
            isUtc: true,
          ).toLocal();
          final DateTime day = DateTime(d.year, d.month, d.day);
          byDay[day] = (byDay[day] ?? 0) + s.distanceM;
          movingMs += s.endMs - s.startMs;
        case TripStay():
          stays.add(s);
          stayMs += s.endMs - s.startMs;
        case TripGap():
          gapMs += s.endMs - s.startMs;
      }
    }
  }

  stays.sort((TripStay a, TripStay b) => a.startMs.compareTo(b.startMs));
  final List<_Acc> accs = <_Acc>[];
  for (final TripStay s in stays) {
    final int ms = s.endMs - s.startMs;
    final double w = ms > 0 ? ms.toDouble() : 1;
    _Acc? best;
    double bestD = kPlaceClusterRadiusM;
    for (final _Acc a in accs) {
      final double d = haversineM(a.center, s.position);
      if (d <= bestD) {
        best = a;
        bestD = d;
      }
    }
    if (best == null) {
      accs.add(_Acc(s.position, w, ms, s.endMs));
    } else {
      best.add(s.position, w, ms, s.endMs);
    }
  }

  final List<PlaceCluster> places =
      <PlaceCluster>[
        for (final _Acc a in accs)
          PlaceCluster(
            center: a.center,
            visits: a.visits,
            totalTime: Duration(milliseconds: a.totalMs),
            lastVisitMs: a.lastMs,
          ),
      ]..sort((PlaceCluster a, PlaceCluster b) {
        final int byTime = b.totalTime.compareTo(a.totalTime);
        if (byTime != 0) return byTime;
        final int byVisits = b.visits.compareTo(a.visits);
        return byVisits != 0
            ? byVisits
            : b.lastVisitMs.compareTo(a.lastVisitMs);
      });

  return PeriodStats(
    tripCount: count,
    distanceByMode: byMode,
    distanceByDay: byDay,
    movingTime: Duration(milliseconds: movingMs),
    stayTime: Duration(milliseconds: stayMs),
    gapTime: Duration(milliseconds: gapMs),
    stayCount: stays.length,
    places: places,
  );
}
