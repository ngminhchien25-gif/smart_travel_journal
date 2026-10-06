import 'package:latlong2/latlong.dart';

import '../../domain/entities/track_point.dart';

class TrackPointModel {
  const TrackPointModel({
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
    required this.timestampMs,
  });

  final double latitude;
  final double longitude;
  final double accuracyM;

  final int timestampMs;

  factory TrackPointModel.fromEntity(TrackPoint p) => TrackPointModel(
        latitude: p.position.latitude,
        longitude: p.position.longitude,
        accuracyM: p.accuracyM,
        timestampMs: p.timestamp.millisecondsSinceEpoch,
      );

  TrackPoint toEntity() => TrackPoint(
        position: LatLng(latitude, longitude),
        accuracyM: accuracyM,
        timestamp: DateTime.fromMillisecondsSinceEpoch(timestampMs, isUtc: true),
      );
}