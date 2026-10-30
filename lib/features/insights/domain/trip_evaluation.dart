import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import 'trip_analysis.dart';
import 'trip_archive.dart';

const List<String> kEvalClasses = <String>['walk', 'bike', 'bus', 'motor'];
const String kUnknownMode = 'unknown';

String? truthClass(String label) => switch (label) {
  'walk' => 'walk',
  'bike' => 'bike',
  'bus' || 'motorbike' || 'car' => 'motor',
  _ => null,
};

class LabeledSpan extends Equatable {
  const LabeledSpan(this.startMs, this.endMs, this.label);

  final int startMs;
  final int endMs;
  final String label;

  int get durationMs => endMs - startMs;

  @override
  List<Object?> get props => <Object?>[startMs, endMs, label];
}

List<LabeledSpan> labelSpans(List<ModeLabelEvent> labels, int endMs) {
  final List<ModeLabelEvent> sorted = List<ModeLabelEvent>.of(labels)
    ..sort(
      (ModeLabelEvent a, ModeLabelEvent b) =>
          a.timestampMs.compareTo(b.timestampMs),
    );
  return <LabeledSpan>[
    for (int i = 0; i < sorted.length; i++)
      LabeledSpan(
        sorted[i].timestampMs,
        i + 1 < sorted.length ? sorted[i + 1].timestampMs : endMs,
        sorted[i].mode,
      ),
  ];
}

int _overlap(int s1, int e1, int s2, int e2) =>
    math.max(0, math.min(e1, e2) - math.max(s1, s2));

double _iou(int s1, int e1, int s2, int e2) {
  final int inter = _overlap(s1, e1, s2, e2);
  final int union = (e1 - s1) + (e2 - s2) - inter;
  return union <= 0 ? 0 : inter / union;
}

Map<String, Map<String, double>> _mergeConfusion(
  Map<String, Map<String, double>> a,
  Map<String, Map<String, double>> b,
) {
  final Map<String, Map<String, double>> out = <String, Map<String, double>>{
    for (final MapEntry<String, Map<String, double>> e in a.entries)
      e.key: Map<String, double>.of(e.value),
  };
  for (final MapEntry<String, Map<String, double>> e in b.entries) {
    final Map<String, double> row = out.putIfAbsent(
      e.key,
      () => <String, double>{},
    );
    for (final MapEntry<String, double> c in e.value.entries) {
      row[c.key] = (row[c.key] ?? 0) + c.value;
    }
  }
  return out;
}

String _f(double v, [int digits = 2]) =>
    v.toStringAsFixed(digits).replaceAll('.', ',');

class TripEvaluation extends Equatable {
  const TripEvaluation({
    this.truthStays = 0,
    this.detectedStays = 0,
    this.matchedStays = 0,
    this.missedTooShort = 0,
    this.missedGpsLoss = 0,
    this.missedOther = 0,
    this.confusionSeconds = const <String, Map<String, double>>{},
    this.truthMovingSeconds = 0,
    this.coveredSeconds = 0,
  });

  final int truthStays;
  final int detectedStays;
  final int matchedStays;
  final int missedTooShort;
  final int missedGpsLoss;
  final int missedOther;

  final Map<String, Map<String, double>> confusionSeconds;
  final double truthMovingSeconds;
  final double coveredSeconds;

  TripEvaluation operator +(TripEvaluation o) => TripEvaluation(
    truthStays: truthStays + o.truthStays,
    detectedStays: detectedStays + o.detectedStays,
    matchedStays: matchedStays + o.matchedStays,
    missedTooShort: missedTooShort + o.missedTooShort,
    missedGpsLoss: missedGpsLoss + o.missedGpsLoss,
    missedOther: missedOther + o.missedOther,
    confusionSeconds: _mergeConfusion(confusionSeconds, o.confusionSeconds),
    truthMovingSeconds: truthMovingSeconds + o.truthMovingSeconds,
    coveredSeconds: coveredSeconds + o.coveredSeconds,
  );

  double get stayPrecision =>
      detectedStays == 0 ? 0 : matchedStays / detectedStays;

  double get stayRecall => truthStays == 0 ? 0 : matchedStays / truthStays;

  double get stayRecallDetectable {
    final int d = truthStays - missedTooShort;
    return d <= 0 ? 0 : matchedStays / d;
  }

  double get coverage =>
      truthMovingSeconds == 0 ? 0 : coveredSeconds / truthMovingSeconds;

  double get classifiedSeconds {
    double s = 0;
    for (final Map<String, double> row in confusionSeconds.values) {
      for (final MapEntry<String, double> e in row.entries) {
        if (e.key != kUnknownMode) s += e.value;
      }
    }
    return s;
  }

  double get modeAccuracy {
    final double total = classifiedSeconds;
    if (total == 0) return 0;
    double ok = 0;
    for (final String c in kEvalClasses) {
      ok += confusionSeconds[c]?[c] ?? 0;
    }
    return ok / total;
  }

  double? modeRecall(String c) {
    final Map<String, double>? row = confusionSeconds[c];
    if (row == null) return null;
    double total = 0;
    for (final MapEntry<String, double> e in row.entries) {
      if (e.key != kUnknownMode) total += e.value;
    }
    return total == 0 ? null : (row[c] ?? 0) / total;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'stays': <String, Object?>{
      'truth': truthStays,
      'detected': detectedStays,
      'matched': matchedStays,
      'precision': stayPrecision,
      'recall': stayRecall,
      'recall_detectable': stayRecallDetectable,
      'missed_too_short': missedTooShort,
      'missed_gps_loss': missedGpsLoss,
      'missed_other': missedOther,
    },
    'modes': <String, Object?>{
      'accuracy': modeAccuracy,
      'classified_seconds': classifiedSeconds,
      'truth_moving_seconds': truthMovingSeconds,
      'gps_coverage': coverage,
      'recall': <String, Object?>{
        for (final String c in kEvalClasses) c: modeRecall(c),
      },
      'confusion_seconds': confusionSeconds,
    },
  };

  String report() {
    final StringBuffer b = StringBuffer()
      ..writeln(
        'Điểm dừng: $truthStays thật, $detectedStays phát hiện, $matchedStays khớp',
      )
      ..writeln(
        '  precision ${_f(stayPrecision)}, recall ${_f(stayRecall)}, '
        'recall trên điểm dừng đủ dài ${_f(stayRecallDetectable)}',
      )
      ..writeln(
        '  bỏ sót: $missedTooShort quá ngắn, $missedGpsLoss do mất GPS, '
        '$missedOther lý do khác',
      )
      ..writeln(
        'Phương tiện: độ phủ GPS ${_f(coverage * 100, 0)}% thời gian di chuyển thật; '
        'độ chính xác ${_f(modeAccuracy)} trên ${_f(classifiedSeconds / 60, 1)} phút được phân loại',
      );
    for (final String c in kEvalClasses) {
      final double? r = modeRecall(c);
      if (r != null) b.writeln('  $c: recall ${_f(r)}');
    }
    for (final MapEntry<String, Map<String, double>> row
        in confusionSeconds.entries) {
      b.writeln(
        '  thật=${row.key}: ${row.value.entries.map((MapEntry<String, double> e) => '${e.key} ${_f(e.value, 0)}s').join(', ')}',
      );
    }
    return b.toString();
  }

  @override
  List<Object?> get props => <Object?>[
    truthStays,
    detectedStays,
    matchedStays,
    missedTooShort,
    missedGpsLoss,
    missedOther,
    confusionSeconds,
    truthMovingSeconds,
    coveredSeconds,
  ];
}

TripEvaluation evaluateTrip({
  required List<TripSegment> segments,
  required List<LabeledSpan> truth,
  TripAnalysisConfig config = const TripAnalysisConfig(),
  double minIou = 0.5,
}) {
  // ---- Điểm dừng ----
  final List<LabeledSpan> truthStays = <LabeledSpan>[
    for (final LabeledSpan s in truth)
      if (s.label == 'stay' && s.durationMs > 0) s,
  ];
  final List<TripStay> detected = segments.whereType<TripStay>().toList();
  final List<TripGap> gaps = segments.whereType<TripGap>().toList();

  final Set<int> used = <int>{};
  int matched = 0;
  for (final TripStay d in detected) {
    int best = -1;
    double bestIou = 0;
    for (int i = 0; i < truthStays.length; i++) {
      if (used.contains(i)) continue;
      final double iou = _iou(
        d.startMs,
        d.endMs,
        truthStays[i].startMs,
        truthStays[i].endMs,
      );
      if (iou > bestIou) {
        bestIou = iou;
        best = i;
      }
    }
    if (best >= 0 && bestIou >= minIou) {
      used.add(best);
      matched++;
    }
  }

  final int minStayMs = (config.stayMinSec * 1000).round();
  int tooShort = 0;
  int gpsLoss = 0;
  int other = 0;
  for (int i = 0; i < truthStays.length; i++) {
    if (used.contains(i)) continue;
    final LabeledSpan t = truthStays[i];
    if (t.durationMs < minStayMs) {
      tooShort++;
      continue;
    }
    int covered = 0;
    for (final TripGap g in gaps) {
      covered += _overlap(g.startMs, g.endMs, t.startMs, t.endMs);
    }
    if (covered >= 0.5 * t.durationMs) {
      gpsLoss++;
    } else {
      other++;
    }
  }

  // ---- Phương tiện ----
  final List<LabeledSpan> moving = <LabeledSpan>[
    for (final LabeledSpan s in truth)
      if (truthClass(s.label) != null && s.durationMs > 0) s,
  ];
  double movingSec = 0;
  for (final LabeledSpan m in moving) {
    movingSec += m.durationMs / 1000;
  }

  final Map<String, Map<String, double>> confusion =
      <String, Map<String, double>>{};
  double coveredSec = 0;
  for (final TripLeg leg in segments.whereType<TripLeg>()) {
    for (final LabeledSpan m in moving) {
      final int ov = _overlap(leg.startMs, leg.endMs, m.startMs, m.endMs);
      if (ov <= 0) continue;
      final String t = truthClass(m.label)!;
      final Map<String, double> row = confusion.putIfAbsent(
        t,
        () => <String, double>{},
      );
      row[leg.mode] = (row[leg.mode] ?? 0) + ov / 1000;
      coveredSec += ov / 1000;
    }
  }

  return TripEvaluation(
    truthStays: truthStays.length,
    detectedStays: detected.length,
    matchedStays: matched,
    missedTooShort: tooShort,
    missedGpsLoss: gpsLoss,
    missedOther: other,
    confusionSeconds: confusion,
    truthMovingSeconds: movingSec,
    coveredSeconds: coveredSec,
  );
}
