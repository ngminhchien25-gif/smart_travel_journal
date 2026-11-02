import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/radius_filter.dart';

class RadiusFilterState extends Equatable {
  const RadiusFilterState({
    this.enabled = false,
    this.radiusM = 500,
    this.showNotes = true,
    this.showPlaces = true,
  });

  final bool enabled;
  final double radiusM;
  final bool showNotes;
  final bool showPlaces;

  RadiusFilterState copyWith({
    bool? enabled,
    double? radiusM,
    bool? showNotes,
    bool? showPlaces,
  }) => RadiusFilterState(
    enabled: enabled ?? this.enabled,
    radiusM: radiusM ?? this.radiusM,
    showNotes: showNotes ?? this.showNotes,
    showPlaces: showPlaces ?? this.showPlaces,
  );

  @override
  List<Object?> get props => <Object?>[enabled, radiusM, showNotes, showPlaces];
}

class RadiusFilterCubit extends Cubit<RadiusFilterState> {
  RadiusFilterCubit() : super(const RadiusFilterState());

  void toggle() => emit(state.copyWith(enabled: !state.enabled));

  void setRadius(double meters) =>
      emit(state.copyWith(radiusM: snapRadius(meters)));

  void toggleNotes() {
    if (state.showNotes && !state.showPlaces) return;
    emit(state.copyWith(showNotes: !state.showNotes));
  }

  void togglePlaces() {
    if (state.showPlaces && !state.showNotes) return;
    emit(state.copyWith(showPlaces: !state.showPlaces));
  }
}
