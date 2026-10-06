import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

class TrackPoint extends Equatable {
  const TrackPoint({
    required this.position,
    required this.accuracyM,
    required this.timestamp,
  });

  final LatLng position;

  final double accuracyM;

  final DateTime timestamp;

  @override
  List<Object?> get props => <Object?>[position, accuracyM, timestamp];
}