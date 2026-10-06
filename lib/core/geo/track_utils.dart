import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'geo_utils.dart';

const double _metersPerDegree = 111320.0;

double distanceToSegmentM(LatLng p, LatLng a, LatLng b) {
  final double k = math.cos(a.latitudeInRad); 
  double x(LatLng q) => (q.longitude - a.longitude) * _metersPerDegree * k;
  double y(LatLng q) => (q.latitude - a.latitude) * _metersPerDegree;

  final double bx = x(b), by = y(b), px = x(p), py = y(p);
  final double len2 = bx * bx + by * by;
  if (len2 == 0) return math.sqrt(px * px + py * py);

  final double t = ((px * bx + py * by) / len2).clamp(0.0, 1.0);
  final double dx = px - t * bx, dy = py - t * by;
  return math.sqrt(dx * dx + dy * dy);
}
double trackLengthM(List<LatLng> points) {
  double total = 0;
  for (int i = 1; i < points.length; i++) {
    total += haversineM(points[i - 1], points[i]);
  }
  return total;
}

List<T> simplifyTrack<T>(
  List<T> points,
  LatLng Function(T item) positionOf, {
  double epsilonM = 5,
}) {
  assert(epsilonM >= 0);
  if (points.length < 3) return List<T>.of(points);

  final List<bool> keep = List<bool>.filled(points.length, false);
  keep[0] = true;
  keep[points.length - 1] = true;

  final List<(int, int)> stack = <(int, int)>[(0, points.length - 1)];
  while (stack.isNotEmpty) {
    final (int s, int e) = stack.removeLast();
    double maxD = 0;
    int idx = -1;
    for (int i = s + 1; i < e; i++) {
      final double d = distanceToSegmentM(
        positionOf(points[i]),
        positionOf(points[s]),
        positionOf(points[e]),
      );
      if (d > maxD) {
        maxD = d;
        idx = i;
      }
    }
    if (idx != -1 && maxD > epsilonM) {
      keep[idx] = true;
      stack
        ..add((s, idx))
        ..add((idx, e));
    }
  }
  return <T>[
    for (int i = 0; i < points.length; i++)
      if (keep[i]) points[i],
  ];
}