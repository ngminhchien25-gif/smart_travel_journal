import 'package:latlong2/latlong.dart';

import '../../notes/domain/entities/note_category.dart';
import '../../../core/geo/geo_utils.dart';
import '../../places/domain/entities/place.dart';

const List<double> kRadiusSteps = <double>[
  100,
  200,
  300,
  500,
  1000,
  2000,
  3000,
  5000,
];

const int kMaxPlaceMarkers = 80;

const double kSavedNoteRadiusM = 25;

double snapRadius(double meters) {
  double best = kRadiusSteps.first;
  for (final double step in kRadiusSteps) {
    if ((step - meters).abs() < (best - meters).abs()) best = step;
  }
  return best;
}

String formatRadius(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  if (meters % 1000 == 0) return '${(meters / 1000).round()} km';
  return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

List<T> filterByRadius<T>(
  Iterable<T> items,
  LatLng Function(T item) positionOf,
  LatLng center,
  double radiusM,
) {
  final List<({T item, double distanceM})> hits = withinRadius<T>(
    items.toList(),
    positionOf,
    center,
    radiusM,
  );
  return <T>[for (final ({T item, double distanceM}) h in hits) h.item];
}

List<PlaceDistance> selectPlacesToShow({
  required List<PlaceDistance> places,
  required LatLng center,
  required double radiusM,
  required List<LatLng> notePositions,
  bool Function(Place place)? categoryAllowed,
}) {
  final List<({PlaceDistance item, double distanceM})> inside =
      List<({PlaceDistance item, double distanceM})>.of(
        withinRadius<PlaceDistance>(
          places,
          (PlaceDistance pd) => pd.place.position,
          center,
          radiusM,
        ),
      )..sort((a, b) => a.distanceM.compareTo(b.distanceM));

  final List<PlaceDistance> out = <PlaceDistance>[];
  for (final ({PlaceDistance item, double distanceM}) r in inside) {
    final Place p = r.item.place;
    if (p.category == NoteCategory.other) continue;
    if (categoryAllowed != null && !categoryAllowed(p)) continue;
    if (notePositions.any(
      (LatLng n) => haversineM(n, p.position) <= kSavedNoteRadiusM,
    )) {
      continue;
    }
    out.add(PlaceDistance(place: p, distanceM: r.distanceM));
  }
  return out;
}
