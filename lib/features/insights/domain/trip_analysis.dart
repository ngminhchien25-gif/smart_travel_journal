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
  });

  final LatLng position;

  @override
  List<Object?> get props => <Object?>[startMs, endMs, position];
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
    this.stayMinSec = 180,
    this.stayMaxDistM = 200,
    this.minLegSec = 90,
    this.windowSec = 60,
    this.stayProbability = 0.95,
    this.minRunDistM = 50,
    this.stayMergeDistM = 100,
  });

  final double stayMinSec;

  final double stayMaxDistM;

  final double minLegSec;

  final double windowSec;
  final double stayProbability;

  final double minRunDistM;
  final double stayMergeDistM;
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
  final List<TripSegment> out = <TripSegment>[];

  if (startedAt != null) {
    final int first = pts.first.timestamp.millisecondsSinceEpoch;
    final int begin = startedAt.millisecondsSinceEpoch;
    if (first - begin >= minStayMs) {
      out.add(
        TripStay(startMs: begin, endMs: first, position: pts.first.position),
      );
    }
  }

  int runStart = 0;
  for (int i = 0; i < pts.length - 1; i++) {
    final TrackPoint a = pts[i];
    final TrackPoint b = pts[i + 1];
    final int dtMs = b.timestamp.difference(a.timestamp).inMilliseconds;
    if (dtMs < config.stayMinSec * 1000) continue;

    _addRun(out, pts.sublist(runStart, i + 1), classifier, config);

    final int startMs = a.timestamp.millisecondsSinceEpoch;
    final int endMs = b.timestamp.millisecondsSinceEpoch;
    if (haversineM(a.position, b.position) <= config.stayMaxDistM) {
      out.add(
        TripStay(
          startMs: startMs,
          endMs: endMs,
          position: LatLng(
            (a.position.latitude + b.position.latitude) / 2,
            (a.position.longitude + b.position.longitude) / 2,
          ),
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
    final int last = pts.last.timestamp.millisecondsSinceEpoch;
    final int finish = endedAt.millisecondsSinceEpoch;
    if (finish - last >= minStayMs) {
      out.add(
        TripStay(startMs: last, endMs: finish, position: pts.last.position),
      );
    }
  }
  return _mergeAdjacentStays(out, config.stayMergeDistM);
}

/// Gộp hai điểm dừng đứng liền nhau (không có chặng nào xen giữa) và ở gần nhau. Xảy ra khi GPS
/// ghi một điểm lẻ giữa lúc đứng yên, hoặc khi điểm cuối của chuyến nằm ngay tại chỗ dừng cuối:
/// một lần dừng thật bị cắt thành hai.
List<TripSegment> _mergeAdjacentStays(List<TripSegment> segs, double maxDistM) {
  final List<TripSegment> out = <TripSegment>[];
  for (final TripSegment s in segs) {
    final TripSegment? prev = out.isEmpty ? null : out.last;
    if (s is TripStay &&
        prev is TripStay &&
        haversineM(prev.position, s.position) <= maxDistM) {
      final LatLng pos = prev.duration >= s.duration
          ? prev.position
          : s.position;
      out[out.length - 1] = TripStay(
        startMs: prev.startMs,
        endMs: s.endMs,
        position: pos,
      );
    } else {
      out.add(s);
    }
  }
  return out;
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

  if (windows.isEmpty) {
    final double lengthM = _pathLengthM(run);
    if (lengthM >= c.minRunDistM) {
      out.add(
        TripLeg(
          startMs: startMs,
          endMs: endMs,
          mode: 'unknown',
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
