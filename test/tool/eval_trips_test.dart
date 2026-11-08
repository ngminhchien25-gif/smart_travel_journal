// test/tool/eval_trips_test.dart
// Chạy: flutter test test/tool/eval_trips_test.dart
// Đo bản phân tích đã triển khai (ModeClassifier.bundled + analyzeTrip) trên chuyến thật.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/domain/mode_classifier.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_archive.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_evaluation.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

const String dataPath = 'ml/data/diago_trips.json';
const Set<String> excludedTripIds = <String>{
  'c82fb210-d4fe-483c-a6d7-c65fab7ca0c3',
};
const String outPath = 'ml/out/trip_eval.json';

void main() {
  final File file = File(dataPath);

  test('đo phân tích trên chuyến thật', () {
    final Map<String, dynamic> json =
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;

    TripEvaluation total = const TripEvaluation();
    int n = 0;
    for (final dynamic t in json['trips'] as List<dynamic>) {
      final Map<String, dynamic> trip = t as Map<String, dynamic>;
      if (excludedTripIds.contains(trip['id'])) continue;
      final List<TrackPoint> points = <TrackPoint>[
        for (final dynamic p in trip['points'] as List<dynamic>)
          TrackPoint(
            position: LatLng(
              (p[1] as num).toDouble(),
              (p[2] as num).toDouble(),
            ),
            accuracyM: (p[3] as num).toDouble(),
            timestamp: DateTime.fromMillisecondsSinceEpoch(
              p[0] as int,
              isUtc: true,
            ),
          ),
      ];
      if (points.length < 2) continue;
      final List<ModeLabelEvent> labels = <ModeLabelEvent>[
        for (final dynamic l in trip['labels'] as List<dynamic>)
          ModeLabelEvent(l[0] as int, l[1] as String),
      ];
      final int startMs = trip['start_ms'] as int;
      final int endMs =
          (trip['end_ms'] as int?) ??
          points.last.timestamp.millisecondsSinceEpoch;

      final List<TripSegment> segments = analyzeTrip(
        points,
        ModeClassifier.bundled,
        startedAt: DateTime.fromMillisecondsSinceEpoch(startMs, isUtc: true),
        endedAt: DateTime.fromMillisecondsSinceEpoch(endMs, isUtc: true),
      );
      final TripEvaluation e = evaluateTrip(
        segments: segments,
        truth: labelSpans(labels, endMs),
      );

      n++;
      // ignore: avoid_print
      print(
        '--- Chuyến $n (${trip['id']}), ${points.length} điểm ---\n${e.report()}',
      );
      total = total + e;
    }

    // ignore: avoid_print
    print('===== TỔNG HỢP $n chuyến =====\n${total.report()}');
    Directory('ml/out').createSync(recursive: true);
    File(outPath).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(total.toJson()),
    );
    expect(n, greaterThan(0));
  }, skip: file.existsSync() ? null : 'Chưa có $dataPath');
}
