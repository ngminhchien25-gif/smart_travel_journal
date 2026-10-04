import 'package:geolocator/geolocator.dart';

import '../../domain/entities/geo_position.dart';

class GeoPositionModel extends GeoPosition {
  const GeoPositionModel({
    required super.latitude,
    required super.longitude,
    required super.accuracyMeters,
    required super.timestamp,
  });

  factory GeoPositionModel.fromGeolocator(Position position) {
    return GeoPositionModel(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracy,
      timestamp: position.timestamp,
    );
  }
}