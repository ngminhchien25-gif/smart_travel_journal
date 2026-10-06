import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/journey.dart';

enum JourneyStatus { idle, starting, recording, stopping }

class JourneyState extends Equatable {
  const JourneyState({
    this.status = JourneyStatus.idle,
    this.journey,
    this.path = const <LatLng>[],
    this.distanceM = 0,
    this.pointCount = 0,
    this.errorMessage,
    this.lastFinished,
  });

  final JourneyStatus status;

  final Journey? journey;

  final List<LatLng> path;
  final double distanceM;
  final int pointCount;
  final String? errorMessage;

  final Journey? lastFinished;

  bool get isRecording => status == JourneyStatus.recording;

  JourneyState copyWith({
    JourneyStatus? status,
    Journey? journey,
    List<LatLng>? path,
    double? distanceM,
    int? pointCount,
    String? errorMessage,
    bool clearError = false,
  }) {
    return JourneyState(
      status: status ?? this.status,
      journey: journey ?? this.journey,
      path: path ?? this.path,
      distanceM: distanceM ?? this.distanceM,
      pointCount: pointCount ?? this.pointCount,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastFinished: lastFinished,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        status, journey, path, distanceM, pointCount, errorMessage, lastFinished,
      ];
}