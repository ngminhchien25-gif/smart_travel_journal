import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/track_point.dart';
import '../repositories/journey_repository.dart';

class GetActiveTrack implements UseCase<List<TrackPoint>, String> {
  const GetActiveTrack(this._repository);

  final JourneyRepository _repository;

  @override
  Future<Either<Failure, List<TrackPoint>>> call(String journeyId) =>
      _repository.getTrack(journeyId);
}