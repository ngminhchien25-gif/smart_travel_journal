import 'package:equatable/equatable.dart';

class ScoreWeights extends Equatable {
  const ScoreWeights({
    this.distance = 0.35,
    this.category = 0.30,
    this.rating = 0.20,
    this.time = 0.15,
  });

  final double distance;
  final double category;
  final double rating;
  final double time;

  double get sum => distance + category + rating + time;
  ScoreWeights withoutCategory() {
    final double rest = distance + rating + time;
    return ScoreWeights(
      distance: distance / rest,
      category: 0,
      rating: rating / rest,
      time: time / rest,
    );
  }

  @override
  List<Object?> get props => <Object?>[distance, category, rating, time];
}