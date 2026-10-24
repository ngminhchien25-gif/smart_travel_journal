import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/geo/geo_utils.dart';
import '../../../../core/utils/either_x.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../../domain/usecases/get_ai_suggestions.dart';
import 'ai_places_state.dart';

class AiPlacesCubit extends Cubit<AiPlacesState> {
  AiPlacesCubit({
    required GetAiSuggestions getAiSuggestions,
    required LatLng origin,
    this.autoExpand = false,
    DateTime Function()? clock,
  })  : _getAiSuggestions = getAiSuggestions,
        _origin = origin,
        _clock = clock ?? DateTime.now,
        super(const AiPlacesState());

  static const List<double> radiusOptions = <double>[500, 1000, 2000];

  static const double reuseDistanceM = 300;

  final bool autoExpand;

  final GetAiSuggestions _getAiSuggestions;
  final DateTime Function() _clock;
  LatLng _origin;

  DateTime? _generatedAt;
  int _requestId = 0;

  bool get _isFresh =>
      _generatedAt != null &&
      _clock().toUtc().difference(_generatedAt!) < GetAiSuggestions.cacheTtl;

  Future<void> attach(LatLng origin) async {
    final double moved = haversineM(_origin, origin);
    _origin = origin;

    if (state.status == AiPlacesStatus.loading) return;
    if (state.status == AiPlacesStatus.success &&
        moved <= reuseDistanceM &&
        _isFresh) {
      return;
    }
    if (state.status != AiPlacesStatus.idle) {
      _requestId++;
      emit(AiPlacesState(radiusM: state.radiusM));
    }
    await _restoreFromCache();
  }

  Future<void> _restoreFromCache() async {
    final int id = ++_requestId;
    final double requested = state.radiusM;
    final List<double> radii = <double>[
      requested,
      if (autoExpand) ...radiusOptions.where((double r) => r > requested),
    ];

    for (final double r in radii) {
      final Either<Failure, List<AiSuggestion>> result = await _getAiSuggestions(
        GetAiSuggestionsParams(origin: _origin, radiusM: r, cacheOnly: true),
      );
      if (isClosed || id != _requestId) return;

      final List<AiSuggestion>? items = result.rightOrNull;
      if (items != null && items.isNotEmpty) {
        _generatedAt = items.first.generatedAt.toUtc();
        emit(state.copyWith(
          status: AiPlacesStatus.success,
          items: items,
          radiusM: r,
          expandedFromM: r > requested ? requested : null,
        ));
        return;
      }
    }
  }

  Future<void> generate({bool forceRefresh = false}) async {
    if (state.status == AiPlacesStatus.loading) return;

    final int id = ++_requestId;
    emit(state.copyWith(status: AiPlacesStatus.loading, clearError: true));

    final double requested = state.radiusM;
    double radius = requested;
    late Either<Failure, List<AiSuggestion>> result;
    while (true) {
      result = await _getAiSuggestions(GetAiSuggestionsParams(
        origin: _origin,
        radiusM: radius,
        forceRefresh: forceRefresh,
      ));
      if (isClosed || id != _requestId) return;

      final bool emptySuccess =
          result.fold((Failure _) => false, (List<AiSuggestion> l) => l.isEmpty);
      final double? next = autoExpand && emptySuccess ? _nextRadius(radius) : null;
      if (next == null) break;
      radius = next;
    }

    result.fold(
      (Failure f) => emit(state.copyWith(
        status: AiPlacesStatus.failure,
        errorMessage: f.message,
      )),
      (List<AiSuggestion> items) {
        _generatedAt = _clock().toUtc();
        emit(state.copyWith(
          status: AiPlacesStatus.success,
          items: items,
          radiusM: radius,
          expandedFromM: radius > requested ? requested : state.expandedFromM,
        ));
      },
    );
  }

  void setRadius(double radiusM) {
    if (radiusM == state.radiusM) return;
    _requestId++;
    emit(AiPlacesState(radiusM: radiusM));
  }

  static double? _nextRadius(double r) {
    final int i = radiusOptions.indexOf(r);
    return i >= 0 && i < radiusOptions.length - 1 ? radiusOptions[i + 1] : null;
  }
}