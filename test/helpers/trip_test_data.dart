// test/helpers/trip_test_data.dart
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/domain/mode_classifier.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

/// Cây đồ chơi: tốc độ p85 dưới 2 m/s là đi bộ, còn lại là xe cơ giới.
const ModeClassifier toyClassifier = ModeClassifier(
  DecisionTree(
    feature: <int>[2, -1, -1],
    threshold: <double>[2.0, -2.0, -2.0],
    left: <int>[1, -1, -1],
    right: <int>[2, -1, -1],
    klass: <int>[0, 0, 3],
    proba: <double>[0.25, 0.25, 0.25, 0.25, 1, 0, 0, 0, 0, 0, 0, 1],
  ),
  <String>['walk', 'bike', 'bus', 'motor'],
);

const double mPerDeg = 111320.0;
final DateTime baseTime = DateTime.utc(2026, 10, 26, 8);

List<TrackPoint> line({
  double lat0 = 10.0,
  required double speed,
  required int count,
  required double stepSec,
  double startSec = 0,
}) =>
    <TrackPoint>[
      for (int i = 0; i < count; i++)
        TrackPoint(
          position: LatLng(lat0 + speed * stepSec * i / mPerDeg, 106.7),
          accuracyM: 5,
          timestamp: baseTime.add(
            Duration(milliseconds: ((startSec + i * stepSec) * 1000).round()),
          ),
        ),
    ];