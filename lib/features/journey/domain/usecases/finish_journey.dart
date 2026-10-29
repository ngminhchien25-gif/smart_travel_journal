import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/geo/track_utils.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/either_x.dart';
import '../entities/journey.dart';
import '../entities/track_point.dart';
import '../repositories/journey_repository.dart';

class FinishJourneyParams extends Equatable {
  const FinishJourneyParams({required this.journeyId});

  final String journeyId;

  @override
  List<Object?> get props => <Object?>[journeyId];
}

class FinishJourney implements UseCase<Journey, FinishJourneyParams> {
  FinishJourney(
    this._repository, {
    this.epsilonM = 5,
    DateTime Function()? clock,
    this.onRawTrack,
  }) : _clock = clock ?? DateTime.now;

  final JourneyRepository _repository;

  final Future<void> Function(String journeyId, List<TrackPoint> raw)? onRawTrack;

  final double epsilonM;
  final DateTime Function() _clock;

  @override
  Future<Either<Failure, Journey>> call(FinishJourneyParams p) async {
    final Either<Failure, Journey?> activeR = await _repository.getActiveJourney();
    if (activeR.isLeft()) return Left<Failure, Journey>(activeR.leftOrNull!);
    final Journey? active = activeR.rightOrNull;
    if (active == null || active.id != p.journeyId) {
      return const Left<Failure, Journey>(
        ValidationFailure('Không có hành trình đang ghi khớp với yêu cầu'),
      );
    }

    final Either<Failure, List<TrackPoint>> trackR =
        await _repository.getTrack(p.journeyId);
    if (trackR.isLeft()) return Left<Failure, Journey>(trackR.leftOrNull!);
    final List<TrackPoint> raw = trackR.rightOrNull!;

    if (raw.length < 2) {
      return const Left<Failure, Journey>(
        ValidationFailure('Hành trình quá ngắn để lưu'),
      );
    }

    try {
      await onRawTrack?.call(p.journeyId, raw);
    } on Object {
    }

    final double distanceM = trackLengthM(
      raw.map((TrackPoint t) => t.position).toList(),
    );
    final List<TrackPoint> simplified = simplifyTrack<TrackPoint>(
      raw,
      (TrackPoint t) => t.position,
      epsilonM: epsilonM,
    );

    return _repository.finish(active.copyWith(
      endedAt: _clock().toUtc(),
      points: simplified,
      distanceM: distanceM,
      isSynced: false,
    ));
  }
}