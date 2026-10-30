import 'package:equatable/equatable.dart';

import '../../domain/stay_namer.dart';
import '../../domain/trip_analysis.dart';
import '../../domain/trip_correction.dart';
import '../../domain/trip_narrative.dart';

enum TripDiaryStatus { loading, ready, unavailable }

enum NarrativeStatus { idle, loading, ready }

class TripDiaryState extends Equatable {
  const TripDiaryState({
    this.status = TripDiaryStatus.loading,
    this.segments = const <TripSegment>[],
    this.places = const <int, NamedPlace>{},
    this.corrections = const <TripCorrection>[],
    this.message,
    this.narrative,
    this.narrativeStatus = NarrativeStatus.idle,
    this.narrativeNote,
  });

  final TripDiaryStatus status;
  final List<TripSegment> segments;

  final Map<int, NamedPlace> places;
  final List<TripCorrection> corrections;
  final String? message;

  final TripNarrative? narrative;
  final NarrativeStatus narrativeStatus;

  final String? narrativeNote;

  TripDiaryState copyWith({
    TripDiaryStatus? status,
    List<TripSegment>? segments,
    Map<int, NamedPlace>? places,
    List<TripCorrection>? corrections,
    String? message,
    TripNarrative? narrative,
    NarrativeStatus? narrativeStatus,
    String? narrativeNote,
    bool clearNarrativeNote = false,
  }) =>
      TripDiaryState(
        status: status ?? this.status,
        segments: segments ?? this.segments,
        places: places ?? this.places,
        corrections: corrections ?? this.corrections,
        message: message ?? this.message,
        narrative: narrative ?? this.narrative,
        narrativeStatus: narrativeStatus ?? this.narrativeStatus,
        narrativeNote:
            clearNarrativeNote ? null : (narrativeNote ?? this.narrativeNote),
      );

  @override
  List<Object?> get props => <Object?>[
        status, segments, places, corrections, message, narrative,
        narrativeStatus, narrativeNote,
      ];
}