import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../../../places/domain/entities/place.dart';
import '../../../places/domain/repositories/place_repository.dart';

enum RadiusPlacesStatus { idle, loading, ready }

class RadiusPlacesState extends Equatable {
  const RadiusPlacesState({
    this.status = RadiusPlacesStatus.idle,
    this.places = const <PlaceDistance>[],
    this.errorMessage,
  });

  final RadiusPlacesStatus status;
  final List<PlaceDistance> places;
  final String? errorMessage;

  RadiusPlacesState copyWith({
    RadiusPlacesStatus? status,
    List<PlaceDistance>? places,
    String? errorMessage,
    bool clearError = false,
  }) => RadiusPlacesState(
    status: status ?? this.status,
    places: places ?? this.places,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );

  @override
  List<Object?> get props => <Object?>[status, places, errorMessage];
}

class RadiusPlacesCubit extends Cubit<RadiusPlacesState> {
  RadiusPlacesCubit({
    required PlaceRepository Function() repository,
    Duration debounce = const Duration(milliseconds: 600),
  }) : _repository = repository,
       _debounce = debounce,
       super(const RadiusPlacesState());

  static const double fetchRadiusM = 2000;

  final PlaceRepository Function() _repository;
  final Duration _debounce;
  int _request = 0;

  bool _stale(int id) => isClosed || id != _request;

  Future<void> load(LatLng center) async {
    final int id = ++_request;
    final PlaceRepository repo = _repository();
    emit(state.copyWith(status: RadiusPlacesStatus.loading, clearError: true));

    final Either<Failure, List<PlaceDistance>> cached = await repo
        .getPlacesNear(center, fetchRadiusM, cacheOnly: true);
    if (_stale(id)) return;
    final List<PlaceDistance>? cachedItems = cached.fold<List<PlaceDistance>?>(
      (Failure _) => null,
      (List<PlaceDistance> l) => l,
    );
    if (cachedItems != null && cachedItems.isNotEmpty) {
      emit(state.copyWith(places: cachedItems));
    }

    await Future<void>.delayed(_debounce);
    if (_stale(id)) return;

    final Either<Failure, List<PlaceDistance>> fresh = await repo.getPlacesNear(
      center,
      fetchRadiusM,
    );
    if (_stale(id)) return;
    fresh.fold(
      (Failure f) => emit(
        state.copyWith(
          status: RadiusPlacesStatus.ready,
          places: const <PlaceDistance>[],
          errorMessage: f.message,
        ),
      ),
      (List<PlaceDistance> items) => emit(
        state.copyWith(
          status: RadiusPlacesStatus.ready,
          places: items,
          clearError: true,
        ),
      ),
    );
  }

  void clear() {
    _request++;
    emit(const RadiusPlacesState());
  }
}
