import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../domain/repositories/origin_provider.dart';

class GeolocatorOriginProvider implements OriginProvider {
  @override
  Future<LatLng?> currentPosition() async {
    try {
      final Position p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      return LatLng(p.latitude, p.longitude);
    } on Exception {
      try {
        final Position? last = await Geolocator.getLastKnownPosition();
        return last == null ? null : LatLng(last.latitude, last.longitude);
      } on Exception {
        return null;
      }
    }
  }
}