import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../entities/journey.dart';
import '../entities/track_point.dart';

abstract class JourneyRepository {
  Future<Either<Failure, Journey>> start(Journey journey);

  Future<Either<Failure, Journey?>> getActiveJourney();

  Future<Either<Failure, Unit>> appendPoint(String journeyId, TrackPoint point);

  Future<Either<Failure, TrackPoint?>> lastPoint(String journeyId);

  Future<Either<Failure, List<TrackPoint>>> getTrack(String journeyId);

  Future<Either<Failure, Journey>> finish(Journey finished);

  Future<Either<Failure, List<Journey>>> getJourneys();

  Future<Either<Failure, Unit>> deleteJourney(String id);

  Future<Either<Failure, Unit>> discardActive(String journeyId);
}