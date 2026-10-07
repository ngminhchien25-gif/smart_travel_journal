import 'package:equatable/equatable.dart';

import '../../../notes/domain/entities/note.dart';
import 'recommendation_reason.dart';
import 'score_weights.dart';

class ScoreBreakdown extends Equatable {
  const ScoreBreakdown({
    required this.distance,
    required this.category,
    required this.rating,
    required this.time,
    required this.weights,
  });

  final double distance; 
  final double category; 
  final double rating; 
  final double time;
  final ScoreWeights weights;

  @override
  List<Object?> get props => <Object?>[distance, category, rating, time, weights];
}

class Recommendation extends Equatable {
  const Recommendation({
    required this.note,
    required this.score,
    required this.distanceM,
    required this.breakdown,
    required this.reasons,
  });

  final Note note;

  final double score;
  final double distanceM;
  final ScoreBreakdown breakdown;
  final List<RecommendationReason> reasons;

  @override
  List<Object?> get props =>
      <Object?>[note, score, distanceM, breakdown, reasons];
}