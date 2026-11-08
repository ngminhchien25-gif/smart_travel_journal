import '../../../core/geo/geo_utils.dart';
import 'entities/track_point.dart';

const double kDefaultMaxAccuracyM = 30;

class GpsPointFilter {
  const GpsPointFilter({
    this.maxAccuracyM = kDefaultMaxAccuracyM,
    this.maxSpeedMps = 40,
    this.minDistanceM = 10,
  });

  final double maxAccuracyM;
  final double maxSpeedMps;
  final double minDistanceM;
  bool accept(TrackPoint p, TrackPoint? last) {
    if (p.accuracyM > maxAccuracyM) return false;
    if (last == null) return true;

    final double dt =
        p.timestamp.difference(last.timestamp).inMilliseconds / 1000.0;
    if (dt <= 0) return false;

    final double d = haversineM(last.position, p.position);
    if (d / dt > maxSpeedMps) return false;

    return d >= minDistanceM;
  }
}
