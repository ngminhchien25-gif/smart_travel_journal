import 'entities/score_weights.dart';

class RecommendationConfig {
  const RecommendationConfig({
    this.weights = const ScoreWeights(),
    this.minNotesForProfile = 5,
    this.bayesPriorCount = 3,
    this.smoothing = 1,
    this.unratedWeight = 3,
    this.neutralRating = 3,
    this.favoriteThreshold = 0.7,
    this.goodTimeThreshold = 0.9,
    this.highRatingThreshold = 4.0,
  });

  final ScoreWeights weights;

  final int minNotesForProfile;

  final int bayesPriorCount;

  final double smoothing;

  final double unratedWeight;

  final double neutralRating;

  final double favoriteThreshold;
  final double goodTimeThreshold;
  final double highRatingThreshold;
}