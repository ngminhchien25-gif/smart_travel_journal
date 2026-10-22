import 'package:equatable/equatable.dart';

import '../../../notes/domain/entities/note_category.dart';
import '../../../recommendation/domain/entities/time_slot.dart';
import 'place.dart';

class AiPick extends Equatable {
  const AiPick({
    required this.placeId,
    required this.score,
    required this.reason,
    this.bestFor,
    this.tip,
  });

  final String placeId;
  final double score;
  final String reason;

  final String? bestFor;

  final String? tip;

  @override
  List<Object?> get props => <Object?>[placeId, score, reason, bestFor, tip];
}

class CachedPicks extends Equatable {
  const CachedPicks({required this.generatedAt, required this.picks});

  final DateTime generatedAt;
  final List<AiPick> picks;

  @override
  List<Object?> get props => <Object?>[generatedAt, picks];
}

class AiContext extends Equatable {
  const AiContext({
    required this.slot,
    required this.hour,
    required this.places,
    required this.topK,
    this.profile,
  });

  final TimeSlot slot;
  final int hour;

  final Map<NoteCategory, double>? profile;
  final List<PlaceDistance> places;
  final int topK;

  @override
  List<Object?> get props => <Object?>[slot, hour, profile, places, topK];
}

class AiSuggestion extends Equatable {
  const AiSuggestion({
    required this.place,
    required this.distanceM,
    required this.score,
    required this.reason,
    required this.generatedAt,
    this.bestFor,
    this.tip,
  });

  final Place place;
  final double distanceM;
  final double score;
  final String reason;
  final DateTime generatedAt;
  final String? bestFor;
  final String? tip;

  @override
  List<Object?> get props =>
      <Object?>[place, distanceM, score, reason, generatedAt, bestFor, tip];
}