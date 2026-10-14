import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/ai_suggestion.dart';
import '../../domain/usecases/get_ai_suggestions.dart';
import 'ai_places_state.dart';

class AiPlacesCubit extends Cubit<AiPlacesState> {
  AiPlacesCubit({
    required GetAiSuggestions getAiSuggestions,
    required LatLng origin,
  })  : _getAiSuggestions = getAiSuggestions,
        _origin = origin,
        super(const AiPlacesState());

  static const List<double> radiusOptions = <double>[500, 1000, 2000];

  final GetAiSuggestions _getAiSuggestions;
  final LatLng _origin;

  int _requestId = 0;
  Future<void> generate({bool forceRefresh = false}) async {
    if (state.status == AiPlacesStatus.loading) return;

    final int id = ++_requestId;
    emit(state.copyWith(status: AiPlacesStatus.loading, clearError: true));

    final result = await _getAiSuggestions(GetAiSuggestionsParams(
      origin: _origin,
      radiusM: state.radiusM,
      forceRefresh: forceRefresh,
    ));
    if (isClosed || id != _requestId) return;

    result.fold(
      (f) => emit(state.copyWith(
        status: AiPlacesStatus.failure,
        errorMessage: f.message,
      )),
      (List<AiSuggestion> items) => emit(state.copyWith(
        status: AiPlacesStatus.success,
        items: items,
      )),
    );
  }

  void setRadius(double radiusM) {
    if (radiusM == state.radiusM) return;
    _requestId++;
    emit(AiPlacesState(radiusM: radiusM));
  }
}