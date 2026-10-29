import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import '../../journey/domain/entities/track_point.dart';
import '../domain/trip_archive.dart';

class HiveTripArchive implements TripArchive {
  HiveTripArchive(this._box);

  static const String boxName = 'trip_archive';

  final Box<String> _box;

  static String _rawKey(String id) => 'raw:$id';
  static String _labelKey(String id) => 'labels:$id';

  @override
  Future<void> saveRaw(String journeyId, List<TrackPoint> raw) {
    final List<List<Object>> rows = <List<Object>>[
      for (final TrackPoint p in raw)
        <Object>[
          p.timestamp.millisecondsSinceEpoch,
          double.parse(p.position.latitude.toStringAsFixed(6)),
          double.parse(p.position.longitude.toStringAsFixed(6)),
          double.parse(p.accuracyM.toStringAsFixed(1)),
        ],
    ];
    return _box.put(_rawKey(journeyId), jsonEncode(rows));
  }

  @override
  List<TrackPoint>? readRaw(String journeyId) {
    final String? s = _box.get(_rawKey(journeyId));
    if (s == null) return null;
    try {
      final List<dynamic> rows = jsonDecode(s) as List<dynamic>;
      return <TrackPoint>[
        for (final dynamic r in rows)
          TrackPoint(
            position: LatLng((r[1] as num).toDouble(), (r[2] as num).toDouble()),
            accuracyM: (r[3] as num).toDouble(),
            timestamp: DateTime.fromMillisecondsSinceEpoch(r[0] as int, isUtc: true),
          ),
      ];
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  @override
  Future<void> addLabel(String journeyId, int timestampMs, String mode) {
    final List<ModeLabelEvent> all = readLabels(journeyId);
    final List<List<Object>> rows = <List<Object>>[
      for (final ModeLabelEvent e in all) <Object>[e.timestampMs, e.mode],
      <Object>[timestampMs, mode],
    ];
    return _box.put(_labelKey(journeyId), jsonEncode(rows));
  }

  @override
  List<ModeLabelEvent> readLabels(String journeyId) {
    final String? s = _box.get(_labelKey(journeyId));
    if (s == null) return const <ModeLabelEvent>[];
    try {
      return <ModeLabelEvent>[
        for (final dynamic r in jsonDecode(s) as List<dynamic>)
          ModeLabelEvent(r[0] as int, r[1] as String),
      ];
    } on FormatException {
      return const <ModeLabelEvent>[];
    } on TypeError {
      return const <ModeLabelEvent>[];
    }
  }
}