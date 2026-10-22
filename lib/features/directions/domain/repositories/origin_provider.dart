import 'package:latlong2/latlong.dart';

abstract interface class OriginProvider {
  Future<LatLng?> currentPosition();
}