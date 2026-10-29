import 'package:equatable/equatable.dart';

import '../../domain/stay_namer.dart';
import '../../domain/trip_analysis.dart';
import '../../domain/trip_correction.dart';

enum TripDiaryStatus { loading, ready, unavailable }

class TripDiaryState extends Equatable {
  const TripDiaryState({
    this.status = TripDiaryStatus.loading,
    this.segments = const <TripSegment>[],
    this.places = const <int, NamedPlace>{},
    this.corrections = const <TripCorrection>[],
    this.message,
  });

  final TripDiaryStatus status;
  final List<TripSegment> segments;

  final Map<int, NamedPlace> places;
  final List<TripCorrection> corrections;
  final String? message;

  TripDiaryState copyWith({
    TripDiaryStatus? status,
    List<TripSegment>? segments,
    Map<int, NamedPlace>? places,
    List<TripCorrection>? corrections,
    String? message,
  }) =>
      TripDiaryState(
        status: status ?? this.status,
        segments: segments ?? this.segments,
        places: places ?? this.places,
        corrections: corrections ?? this.corrections,
        message: message ?? this.message,
      );

  @override
  List<Object?> get props =>
      <Object?>[status, segments, places, corrections, message];
}