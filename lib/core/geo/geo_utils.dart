import 'dart:math' as math;
import 'package:latlong2/latlong.dart';

const double earthRadiusM = 6371000.0;

const double _metersPerDegree = 111320.0;
double haversineM(LatLng a, LatLng b) {
  final double dLat = (b.latitude - a.latitude) * math.pi / 180;
  final double dLng = (b.longitude - a.longitude) * math.pi / 180;
  final double h = math.pow(math.sin(dLat / 2), 2) +
      math.cos(a.latitudeInRad) *
          math.cos(b.latitudeInRad) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * earthRadiusM * math.asin(math.sqrt(h));
}

List<({T item, double distanceM})> withinRadius<T>(
  Iterable<T> items,
  LatLng Function(T item) positionOf,
  LatLng center,
  double radiusM,
) {
  final double dLat = radiusM / _metersPerDegree;
  final double cosLat = math.max(math.cos(center.latitudeInRad), 1e-6);
  final double dLng = radiusM / (_metersPerDegree * cosLat);

  final List<({T item, double distanceM})> result = <({T item, double distanceM})>[];
  for (final T item in items) {
    final LatLng p = positionOf(item);
    if ((p.latitude - center.latitude).abs() > dLat) continue;
    if ((p.longitude - center.longitude).abs() > dLng) continue;
    final double d = haversineM(center, p);
    if (d <= radiusM) result.add((item: item, distanceM: d));
  }
  result.sort((a, b) => a.distanceM.compareTo(b.distanceM));
  return result;
}