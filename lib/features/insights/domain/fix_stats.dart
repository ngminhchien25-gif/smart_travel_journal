import 'dart:math' as math;

import 'package:equatable/equatable.dart';

class FixStats extends Equatable {
  const FixStats({
    this.total = 0,
    this.accepted = 0,
    this.rejectedByAccuracy = 0,
    this.rejectedOther = 0,
    this.maxRejectedAccuracyM = 0,
    this.longestSilenceMs = 0,
    this.lastFixMs,
  });

  final int total;
  final int accepted;

  final int rejectedByAccuracy;

  final int rejectedOther;
  final double maxRejectedAccuracyM;

  final int longestSilenceMs;
  final int? lastFixMs;

  FixStats add({
    required int timeMs,
    required double accuracyM,
    required bool isAccepted,
    required double accuracyLimitM,
  }) {
    final bool inaccurate = accuracyM > accuracyLimitM;
    final int? last = lastFixMs;
    return FixStats(
      total: total + 1,
      accepted: accepted + (isAccepted ? 1 : 0),
      rejectedByAccuracy:
          rejectedByAccuracy + (!isAccepted && inaccurate ? 1 : 0),
      rejectedOther: rejectedOther + (!isAccepted && !inaccurate ? 1 : 0),
      maxRejectedAccuracyM: !isAccepted && inaccurate
          ? math.max(maxRejectedAccuracyM, accuracyM)
          : maxRejectedAccuracyM,
      longestSilenceMs: last == null
          ? longestSilenceMs
          : math.max(longestSilenceMs, timeMs - last),
      lastFixMs: timeMs,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'total': total,
    'accepted': accepted,
    'rejected_accuracy': rejectedByAccuracy,
    'rejected_other': rejectedOther,
    'max_rejected_accuracy_m': maxRejectedAccuracyM,
    'longest_silence_ms': longestSilenceMs,
  };

  static FixStats? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      return FixStats(
        total: json['total'] as int,
        accepted: json['accepted'] as int,
        rejectedByAccuracy: json['rejected_accuracy'] as int,
        rejectedOther: json['rejected_other'] as int,
        maxRejectedAccuracyM: (json['max_rejected_accuracy_m'] as num)
            .toDouble(),
        longestSilenceMs: json['longest_silence_ms'] as int,
      );
    } on TypeError {
      return null;
    }
  }

  @override
  List<Object?> get props => <Object?>[
    total,
    accepted,
    rejectedByAccuracy,
    rejectedOther,
    maxRejectedAccuracyM,
    longestSilenceMs,
    lastFixMs,
  ];
}

abstract class FixStatsStore {
  FixStats? read(String journeyId);

  Future<void> save(String journeyId, FixStats stats);
}
