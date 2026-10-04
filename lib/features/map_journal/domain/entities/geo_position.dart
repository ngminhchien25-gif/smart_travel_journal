import 'package:equatable/equatable.dart';

class GeoPosition extends Equatable {
  const GeoPosition({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.timestamp,
  });

  final double latitude;
  final double longitude;

  final double accuracyMeters;
  final DateTime timestamp;

  @override
  List<Object?> get props =>
      <Object?>[latitude, longitude, accuracyMeters, timestamp];
}