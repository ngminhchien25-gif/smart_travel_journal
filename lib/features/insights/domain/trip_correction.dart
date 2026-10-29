import 'package:equatable/equatable.dart';

import 'trip_analysis.dart';

const List<String> kCorrectableModes = <String>[
  'walk', 'bike', 'bus', 'motorbike', 'car',
];

class TripCorrection extends Equatable {
  const TripCorrection(this.startMs, this.endMs, this.mode);

  final int startMs;
  final int endMs;
  final String mode;

  @override
  List<Object?> get props => <Object?>[startMs, endMs, mode];
}

abstract class TripCorrectionStore {
  List<TripCorrection> read(String journeyId);

  Future<void> save(String journeyId, TripCorrection correction);
}

String effectiveMode(TripLeg leg, List<TripCorrection> corrections) {
  final int mid = (leg.startMs + leg.endMs) ~/ 2;
  for (int i = corrections.length - 1; i >= 0; i--) {
    final TripCorrection c = corrections[i];
    if (c.startMs <= mid && mid <= c.endMs) return c.mode;
  }
  return leg.mode;
}