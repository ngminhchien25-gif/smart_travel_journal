import 'package:equatable/equatable.dart';

import '../../journey/domain/entities/track_point.dart';
class ModeLabelEvent extends Equatable {
  const ModeLabelEvent(this.timestampMs, this.mode);

  final int timestampMs;
  final String mode;

  @override
  List<Object?> get props => <Object?>[timestampMs, mode];
}

abstract class TripArchive {
  Future<void> saveRaw(String journeyId, List<TrackPoint> raw);

  List<TrackPoint>? readRaw(String journeyId);

  Future<void> addLabel(String journeyId, int timestampMs, String mode);

  List<ModeLabelEvent> readLabels(String journeyId);
}

extension TripArchiveX on TripArchive {
  String? currentLabel(String journeyId) {
    final List<ModeLabelEvent> l = readLabels(journeyId);
    return l.isEmpty ? null : l.last.mode;
  }
}