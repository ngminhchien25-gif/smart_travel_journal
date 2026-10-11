import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/recommendation.dart';
import '../../domain/usecases/dismiss_recommendation.dart';
import '../../domain/usecases/get_recommendations.dart';
import 'recommendation_state.dart';

class RecommendationCubit extends Cubit<RecommendationState> {
  RecommendationCubit({
    required GetRecommendations getRecommendations,
    required DismissRecommendation dismissRecommendation,
  })  : _getRecommendations = getRecommendations,
        _dismissRecommendation = dismissRecommendation,
        super(const RecommendationState(radiusM: defaultRadiusM));

  static const double defaultRadiusM = 2000;
  static const List<double> radiusOptions = <double>[500, 1000, 2000, 5000];

  final GetRecommendations _getRecommendations;
  final DismissRecommendation _dismissRecommendation;

  LatLng? _origin;

  int _requestId = 0;

  Future<void> load(LatLng origin) {
    _origin = origin;
    return _fetch(showLoading: true);
  }

  Future<void> retry() => _fetch(showLoading: true);

  Future<void> setRadius(double radiusM) async {
    if (radiusM == state.radiusM) return;
    emit(state.copyWith(radiusM: radiusM));
    await _fetch(showLoading: true);
  }

  Future<String?> dismiss(String noteId) async {
    final result = await _dismissRecommendation(noteId);
    final String? error = result.fold<String?>((f) => f.message, (_) => null);
    if (error != null) return error;
    if (isClosed) return null;

    emit(state.copyWith(
      items: state.items
          .where((Recommendation r) => r.note.id != noteId)
          .toList(),
    ));
    await _fetch(showLoading: false);
    return null;
  }

  Future<void> _fetch({required bool showLoading}) async {
    final LatLng? origin = _origin;
    if (origin == null) return;

    final int id = ++_requestId;
    if (showLoading) {
      emit(state.copyWith(status: RecommendationStatus.loading, clearError: true));
    }

    final result = await _getRecommendations(
      GetRecommendationsParams(origin: origin, radiusM: state.radiusM),
    );
    if (isClosed || id != _requestId) return;

    result.fold(
      (f) {
        if (showLoading) {
          emit(state.copyWith(
            status: RecommendationStatus.failure,
            errorMessage: f.message,
          ));
        }
      },
      (List<Recommendation> items) => emit(state.copyWith(
        status: RecommendationStatus.success,
        items: items,
        clearError: true,
      )),
    );
  }
}