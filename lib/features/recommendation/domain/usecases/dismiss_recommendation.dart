import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../repositories/recommendation_feedback_repository.dart';

class DismissRecommendation implements UseCase<Unit, String> {
  DismissRecommendation(this._feedback, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final RecommendationFeedbackRepository _feedback;
  final DateTime Function() _clock;

  @override
  Future<Either<Failure, Unit>> call(String noteId) =>
      _feedback.dismiss(noteId, _clock().toUtc());
}