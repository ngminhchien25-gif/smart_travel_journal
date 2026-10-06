import '../entities/track_point.dart';

abstract class LocationTracker {
  Future<void> prepare();

  Stream<TrackPoint> positions();
}

class LocationTrackingException implements Exception {
  const LocationTrackingException(this.message);

  final String message;

  @override
  String toString() => message;
}