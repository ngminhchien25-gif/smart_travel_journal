import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../entities/ai_suggestion.dart';

abstract class AiRecommender {
  Future<Either<Failure, List<AiPick>>> recommend(AiContext context);
}