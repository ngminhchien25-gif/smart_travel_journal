import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../repositories/journey_repository.dart';

class DiscardJourney implements UseCase<Unit, String> {
  const DiscardJourney(this._repository);

  final JourneyRepository _repository;

  @override
  Future<Either<Failure, Unit>> call(String journeyId) =>
      _repository.discardActive(journeyId);
}