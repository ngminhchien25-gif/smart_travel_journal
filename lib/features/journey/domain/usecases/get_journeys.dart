import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/journey.dart';
import '../repositories/journey_repository.dart';

class NoJourneyParams extends Equatable {
  const NoJourneyParams();

  @override
  List<Object?> get props => <Object?>[];
}

class GetJourneys implements UseCase<List<Journey>, NoJourneyParams> {
  const GetJourneys(this._repository);

  final JourneyRepository _repository;

  @override
  Future<Either<Failure, List<Journey>>> call(NoJourneyParams _) =>
      _repository.getJourneys();
}

class GetActiveJourney implements UseCase<Journey?, NoJourneyParams> {
  const GetActiveJourney(this._repository);

  final JourneyRepository _repository;

  @override
  Future<Either<Failure, Journey?>> call(NoJourneyParams _) =>
      _repository.getActiveJourney();
}

class DeleteJourney implements UseCase<Unit, String> {
  const DeleteJourney(this._repository);

  final JourneyRepository _repository;

  @override
  Future<Either<Failure, Unit>> call(String id) => _repository.deleteJourney(id);
}