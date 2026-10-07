import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';

abstract class RecommendationFeedbackRepository {
  Future<Either<Failure, Unit>> dismiss(String noteId, DateTime at);

  Future<Either<Failure, Set<String>>> dismissedSince(DateTime since);
}