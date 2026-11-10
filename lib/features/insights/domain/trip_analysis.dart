import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/geo_utils.dart';
import '../../journey/domain/entities/track_point.dart';
import 'mode_classifier.dart';
import 'mode_smoothing.dart';

sealed class TripSegment extends Equatable {
  const TripSegment({required this.startMs, required this.endMs});

  final int startMs;
  final int endMs;

  Duration get duration => Duration(milliseconds: endMs - startMs);
}

class TripLeg extends TripSegment {
  const TripLeg({
    required super.startMs,
    required super.endMs,
    required this.mode,
    required this.distanceM,
    required this.path,
  });

  final String mode;
  final double distanceM;
  final List<LatLng> path;

  @override
  List<Object?> get props => <Object?>[startMs, endMs, mode, distanceM, path];
}

class TripStay extends TripSegment {
  const TripStay({
    required super.startMs,
    required super.endMs,
    required this.position,
    this.spreadM = 0,
  });

  final LatLng position;

  final double spreadM;

  @override
  List<Object?> get props => <Object?>[startMs, endMs, position, spreadM];
}

class TripGap extends TripSegment {
  const TripGap({
    required super.startMs,
    required super.endMs,
    required this.from,
    required this.to,
  });

  final LatLng from;
  final LatLng to;

  @override
  List<Object?> get props => <Object?>[startMs, endMs, from, to];
}

class TripAnalysisConfig {
  const TripAnalysisConfig({
    this.stayMinSec = 210,
    this.stayMaxDistM = 200,
    this.minLegSec = 90,
    this.windowSec = 60,
    this.stayProbability = 0.95,
    this.minRunDistM = 50,
    this.stayMergeSpreadM = 50,
    this.edgeStayMaxSec = 1800,
    this.fallbackWalkMaxSpeedMps = 2.0,
    this.fallbackMinShortSteps = 3,
    this.fallbackStepMaxGapSec = 60,
    this.sparseWindowCoverage = 0.3,
  });

  final double stayMinSec;

  final double stayMaxDistM;

  final double minLegSec;

  final double windowSec;
  final double stayProbability;

  final double minRunDistM;

  final double stayMergeSpreadM;

  final double edgeStayMaxSec;

  final double fallbackWalkMaxSpeedMps;

  final int fallbackMinShortSteps;

  final double fallbackStepMaxGapSec;
  final double sparseWindowCoverage;
}

class _Span {
  _Span(this.mode, this.startMs, this.endMs);

  String mode;
  int startMs;
  int endMs;
}

double _pathLengthM(List<TrackPoint> pts) {
  double sum = 0;
  for (int i = 1; i < pts.length; i++) {
    sum += haversineM(pts[i - 1].position, pts[i].position);
  }
  return sum;
}

List<TripSegment> analyzeTrip(
  List<TrackPoint> points,
  ModeClassifier classifier, {
  TripAnalysisConfig config = const TripAnalysisConfig(),
  DateTime? startedAt,
  DateTime? endedAt,
}) {
  if (points.length < 2) return const <TripSegment>[];
  final List<TrackPoint> pts = List<TrackPoint>.of(points)
    ..sort((TrackPoint a, TrackPoint b) => a.timestamp.compareTo(b.timestamp));

  final int minStayMs = (config.stayMinSec * 1000).round();
  final int edgeCapMs = (config.edgeStayMaxSec * 1000).round();
  final List<TripSegment> out = <TripSegment>[];

  if (startedAt != null) {
    final TripSegment? edge = _edgeSegment(
      startedAt.millisecondsSinceEpoch,
      pts.first.timestamp.millisecondsSinceEpoch,
      pts.first.position,
      minStayMs,
      edgeCapMs,
    );
    if (edge != null) out.add(edge);
  }

  int runStart = 0;
  for (int i = 0; i < pts.length - 1; i++) {
    final TrackPoint a = pts[i];
    final TrackPoint b = pts[i + 1];
    final int dtMs = b.timestamp.difference(a.timestamp).inMilliseconds;
    if (dtMs < minStayMs) continue;

    _addRun(out, pts.sublist(runStart, i + 1), classifier, config);

    final int startMs = a.timestamp.millisecondsSinceEpoch;
    final int endMs = b.timestamp.millisecondsSinceEpoch;
    final double dist = haversineM(a.position, b.position);
    if (dist <= config.stayMaxDistM) {
      out.add(
        TripStay(
          startMs: startMs,
          endMs: endMs,
          position: LatLng(
            (a.position.latitude + b.position.latitude) / 2,
            (a.position.longitude + b.position.longitude) / 2,
          ),
          spreadM: dist,
        ),
      );
    } else {
      out.add(
        TripGap(
          startMs: startMs,
          endMs: endMs,
          from: a.position,
          to: b.position,
        ),
      );
    }
    runStart = i + 1;
  }
  _addRun(out, pts.sublist(runStart), classifier, config);

  if (endedAt != null) {
    final TripSegment? edge = _edgeSegment(
      pts.last.timestamp.millisecondsSinceEpoch,
      endedAt.millisecondsSinceEpoch,
      pts.last.position,
      minStayMs,
      edgeCapMs,
    );
    if (edge != null) out.add(edge);
  }
  return _mergeAdjacentStays(out, config.stayMergeSpreadM);
}

TripSegment? _edgeSegment(
  int startMs,
  int endMs,
  LatLng position,
  int minStayMs,
  int capMs,
) {
  final int gap = endMs - startMs;
  if (gap < minStayMs) return null;
  if (gap > capMs) {
    return TripGap(
      startMs: startMs,
      endMs: endMs,
      from: position,
      to: position,
    );
  }
  return TripStay(startMs: startMs, endMs: endMs, position: position);
}

List<TripSegment> _mergeAdjacentStays(
  List<TripSegment> segs,
  double maxSpreadM,
) {
  final List<TripSegment> out = <TripSegment>[];
  for (final TripSegment s in segs) {
    final TripSegment? prev = out.isEmpty ? null : out.last;
    if (s is TripStay &&
        prev is TripStay &&
        prev.spreadM <= maxSpreadM &&
        s.spreadM <= maxSpreadM) {
      out[out.length - 1] = TripStay(
        startMs: prev.startMs,
        endMs: s.endMs,
        position: prev.duration >= s.duration ? prev.position : s.position,
        spreadM: math.max(prev.spreadM, s.spreadM),
      );
    } else {
      out.add(s);
    }
  }
  return out;
}

double _median(List<double> v) {
  final List<double> s = List<double>.of(v)..sort();
  final int m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

String _fallbackMode(
  List<TrackPoint> run,
  double lengthM,
  TripAnalysisConfig c,
) {
  final List<double> speeds = <double>[];
  for (int i = 1; i < run.length; i++) {
    final double dt =
        run[i].timestamp.difference(run[i - 1].timestamp).inMilliseconds /
        1000.0;
    if (dt <= 0 || dt > c.fallbackStepMaxGapSec) continue;
    speeds.add(haversineM(run[i - 1].position, run[i].position) / dt);
  }
  final double seconds =
      run.last.timestamp.difference(run.first.timestamp).inMilliseconds /
      1000.0;
  final double speed = speeds.length >= c.fallbackMinShortSteps
      ? _median(speeds)
      : (seconds > 0 ? lengthM / seconds : double.infinity);
  return speed < c.fallbackWalkMaxSpeedMps ? 'walk' : 'unknown';
}

bool _sparseSlowRun(
  List<TrackPoint> run,
  List<ModeWindow> windows,
  TripAnalysisConfig c,
) {
  if (c.sparseWindowCoverage <= 0) return false;
  final int runMs = run.last.timestamp
      .difference(run.first.timestamp)
      .inMilliseconds;
  if (runMs <= 0) return false;
  int covered = 0;
  for (final ModeWindow w in windows) {
    covered += w.endMs - w.startMs;
  }
  if (covered >= c.sparseWindowCoverage * runMs) return false;
  return _fallbackMode(run, _pathLengthM(run), c) == 'walk';
}

void _addRun(
  List<TripSegment> out,
  List<TrackPoint> run,
  ModeClassifier classifier,
  TripAnalysisConfig c,
) {
  if (run.length < 2) return;
  final int startMs = run.first.timestamp.millisecondsSinceEpoch;
  final int endMs = run.last.timestamp.millisecondsSinceEpoch;

  final List<ModeWindow> windows = smoothWindows(
    classifyTrack(run, classifier, windowSec: c.windowSec),
    classifier,
    stay: c.stayProbability,
  );

  if (windows.isEmpty || _sparseSlowRun(run, windows, c)) {
    final double lengthM = _pathLengthM(run);
    if (lengthM >= c.minRunDistM) {
      out.add(
        TripLeg(
          startMs: startMs,
          endMs: endMs,
          mode: _fallbackMode(run, lengthM, c),
          distanceM: lengthM,
          path: <LatLng>[for (final TrackPoint p in run) p.position],
        ),
      );
    }
    return;
  }

  final List<_Span> spans = <_Span>[];
  for (final ModeWindow w in windows) {
    if (spans.isNotEmpty && spans.last.mode == w.mode) {
      spans.last.endMs = w.endMs;
    } else {
      spans.add(_Span(w.mode, w.startMs, w.endMs));
    }
  }

  final int minLegMs = (c.minLegSec * 1000).round();
  bool changed = true;
  while (changed && spans.length > 1) {
    changed = false;
    for (int i = 0; i < spans.length; i++) {
      if (spans[i].endMs - spans[i].startMs >= minLegMs) continue;
      final int into = i > 0 ? i - 1 : i + 1;
      spans[into].startMs = math.min(spans[into].startMs, spans[i].startMs);
      spans[into].endMs = math.max(spans[into].endMs, spans[i].endMs);
      spans.removeAt(i);
      for (int j = spans.length - 1; j > 0; j--) {
        if (spans[j].mode == spans[j - 1].mode) {
          spans[j - 1].endMs = spans[j].endMs;
          spans.removeAt(j);
        }
      }
      changed = true;
      break;
    }
  }

  final int n = spans.length;
  for (int i = 0; i < n; i++) {
    final int from = i == 0
        ? startMs
        : (spans[i - 1].endMs + spans[i].startMs) ~/ 2;
    final int to = i == n - 1
        ? endMs
        : (spans[i].endMs + spans[i + 1].startMs) ~/ 2;
    final List<TrackPoint> part = run.where((TrackPoint p) {
      final int t = p.timestamp.millisecondsSinceEpoch;
      return t >= from && t <= to;
    }).toList();
    out.add(
      TripLeg(
        startMs: from,
        endMs: to,
        mode: spans[i].mode,
        distanceM: _pathLengthM(part),
        path: <LatLng>[for (final TrackPoint p in part) p.position],
      ),
    );
  }
}
