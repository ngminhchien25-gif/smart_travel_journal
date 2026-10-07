import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/geo/geo_utils.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/either_x.dart';
import '../../../notes/domain/entities/note.dart';
import '../../../notes/domain/entities/note_category.dart';
import '../../../notes/domain/repositories/note_repository.dart';
import '../../../notes/domain/usecases/get_notes_within_radius.dart';
import '../entities/place_candidate.dart';
import '../entities/recommendation.dart';
import '../recommendation_engine.dart';
import '../repositories/recommendation_feedback_repository.dart';

class GetRecommendationsParams extends Equatable {
  const GetRecommendationsParams({
    required this.origin,
    this.radiusM = 2000,
    this.topK = 10,
  });

  final LatLng origin;
  final double radiusM;
  final int topK;

  @override
  List<Object?> get props => <Object?>[origin, radiusM, topK];
}

class GetRecommendations
    implements UseCase<List<Recommendation>, GetRecommendationsParams> {
  GetRecommendations(
    this._notes,
    this._feedback, {
    RecommendationEngine engine = const RecommendationEngine(),
    DateTime Function()? clock,
  })  : _engine = engine,
        _clock = clock ?? DateTime.now;

  static const Duration dismissWindow = Duration(days: 30);

  final NoteRepository _notes;
  final RecommendationFeedbackRepository _feedback;
  final RecommendationEngine _engine;
  final DateTime Function() _clock;

  @override
  Future<Either<Failure, List<Recommendation>>> call(
    GetRecommendationsParams p,
  ) async {
    if (p.radiusM < GetNotesWithinRadius.minRadiusM ||
        p.radiusM > GetNotesWithinRadius.maxRadiusM) {
      return const Left<Failure, List<Recommendation>>(
        ValidationFailure('Bán kính phải từ 50 m đến 50 km'),
      );
    }

    final DateTime now = _clock().toLocal();

    final Either<Failure, List<Note>> notesR = await _notes.getNotes();
    if (notesR.isLeft()) {
      return Left<Failure, List<Recommendation>>(notesR.leftOrNull!);
    }
    final List<Note> all = notesR.rightOrNull!;

    final Either<Failure, Set<String>> dismissedR =
        await _feedback.dismissedSince(now.subtract(dismissWindow));
    if (dismissedR.isLeft()) {
      return Left<Failure, List<Recommendation>>(dismissedR.leftOrNull!);
    }
    final Set<String> dismissed = dismissedR.rightOrNull!;

    final Iterable<Note> pool = all.where((Note n) =>
        n.category != NoteCategory.warning && !dismissed.contains(n.id));

    final List<PlaceCandidate> candidates = withinRadius<Note>(
      pool,
      (Note n) => n.position,
      p.origin,
      p.radiusM,
    )
        .map((({Note item, double distanceM}) r) => PlaceCandidate(
              note: r.item,
              distanceM: r.distanceM,
              ratingSum: r.item.rating ?? 0,
              ratingCount: r.item.rating == null ? 0 : 1,
            ))
        .toList();

    if (candidates.isEmpty) {
      return const Right<Failure, List<Recommendation>>(<Recommendation>[]);
    }

    return Right<Failure, List<Recommendation>>(_engine.rank(
      candidates: candidates,
      userNotes: all,
      radiusM: p.radiusM,
      now: now,
      topK: p.topK,
    ));
  }
}