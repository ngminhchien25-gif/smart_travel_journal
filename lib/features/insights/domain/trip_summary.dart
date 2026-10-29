import 'package:equatable/equatable.dart';

import 'trip_analysis.dart';
import 'trip_correction.dart';

class TripSummary extends Equatable {
  const TripSummary({
    required this.distanceByMode,
    required this.stayCount,
    required this.stayTime,
    required this.movingTime,
  });

  final Map<String, double> distanceByMode;
  final int stayCount;
  final Duration stayTime;
  final Duration movingTime;

  double get totalDistanceM =>
      distanceByMode.values.fold<double>(0, (double a, double b) => a + b);

  @override
  List<Object?> get props =>
      <Object?>[distanceByMode, stayCount, stayTime, movingTime];
}

TripSummary summarizeTrip(
  List<TripSegment> segments, {
  List<TripCorrection> corrections = const <TripCorrection>[],
}) {
  final Map<String, double> byMode = <String, double>{};
  int stays = 0;
  Duration stayTime = Duration.zero;
  Duration moving = Duration.zero;
  for (final TripSegment s in segments) {
    if (s is TripLeg) {
      final String m = effectiveMode(s, corrections);
      byMode[m] = (byMode[m] ?? 0) + s.distanceM;
      moving += s.duration;
    } else if (s is TripStay) {
      stays++;
      stayTime += s.duration;
    }
  }
  return TripSummary(
    distanceByMode: byMode,
    stayCount: stays,
    stayTime: stayTime,
    movingTime: moving,
  );
}