import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';

import '../../../../core/error/failures.dart';
import '../../domain/repositories/recommendation_feedback_repository.dart';
import '../datasources/interaction_local_data_source.dart';
import '../models/interaction_model.dart';

class RecommendationFeedbackRepositoryImpl
    implements RecommendationFeedbackRepository {
  RecommendationFeedbackRepositoryImpl(this._local);

  final InteractionLocalDataSource _local;

  @override
  Future<Either<Failure, Unit>> dismiss(String noteId, DateTime at) async {
    try {
      await _local.record(InteractionModel(
        noteId: noteId,
        type: InteractionType.dismissed,
        atMs: at.millisecondsSinceEpoch,
      ));
      return const Right<Failure, Unit>(unit);
    } on HiveError catch (e) {
      return Left<Failure, Unit>(CacheFailure('Không lưu được phản hồi: ${e.message}'));
    }
  }

  @override
  Future<Either<Failure, Set<String>>> dismissedSince(DateTime since) async {
    try {
      return Right<Failure, Set<String>>(
        _local.noteIdsSince(
          InteractionType.dismissed,
          since.millisecondsSinceEpoch,
        ),
      );
    } on HiveError catch (e) {
      return Left<Failure, Set<String>>(
        CacheFailure('Không đọc được phản hồi: ${e.message}'),
      );
    }
  }
}