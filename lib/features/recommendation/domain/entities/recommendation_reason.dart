import 'package:equatable/equatable.dart';

import '../../../notes/domain/entities/note_category.dart';
import 'time_slot.dart';
sealed class RecommendationReason extends Equatable {
  const RecommendationReason();

  @override
  List<Object?> get props => <Object?>[];
}

class NearbyReason extends RecommendationReason {
  const NearbyReason(this.distanceM);

  final double distanceM;

  @override
  List<Object?> get props => <Object?>[distanceM];
}

class FavoriteCategoryReason extends RecommendationReason {
  const FavoriteCategoryReason(this.category);

  final NoteCategory category;

  @override
  List<Object?> get props => <Object?>[category];
}

class GoodTimeReason extends RecommendationReason {
  const GoodTimeReason(this.slot);

  final TimeSlot slot;

  @override
  List<Object?> get props => <Object?>[slot];
}

class HighlyRatedReason extends RecommendationReason {
  const HighlyRatedReason(this.rating);

  final double rating;

  @override
  List<Object?> get props => <Object?>[rating];
}