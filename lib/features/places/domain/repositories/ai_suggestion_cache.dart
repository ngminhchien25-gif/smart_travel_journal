import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../entities/ai_suggestion.dart';

abstract class AiSuggestionCache {
  Future<Either<Failure, CachedPicks?>> read(String key);

  Future<Either<Failure, Unit>> write(
    String key,
    DateTime generatedAt,
    List<AiPick> picks,
  );
}