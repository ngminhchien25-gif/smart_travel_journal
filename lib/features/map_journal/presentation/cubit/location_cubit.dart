import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../../domain/entities/geo_position.dart';
import '../../domain/usecases/get_current_position.dart';
import '../../domain/usecases/open_location_settings.dart';
import '../../domain/usecases/watch_position.dart';
import 'location_state.dart';

class LocationCubit extends Cubit<LocationState> {
  LocationCubit({
    required GetCurrentPosition getCurrentPosition,
    required WatchPosition watchPosition,
    required OpenLocationSettings openLocationSettings,
  })  : _getCurrentPosition = getCurrentPosition,
        _watchPosition = watchPosition,
        _openLocationSettings = openLocationSettings,
        super(const LocationState());

  final GetCurrentPosition _getCurrentPosition;
  final WatchPosition _watchPosition;
  final OpenLocationSettings _openLocationSettings;

  StreamSubscription<Either<Failure, GeoPosition>>? _subscription;

  Future<void> locate() async {
    await _subscription?.cancel();
    _subscription = null;

    emit(state.copyWith(status: LocationStatus.loading, clearFailure: true));

    final Either<Failure, GeoPosition> first =
        await _getCurrentPosition(const NoParams());
    if (isClosed) return;

    first.fold(
      (Failure failure) => emit(
        state.copyWith(status: LocationStatus.failure, failure: failure),
      ),
      (GeoPosition position) {
        _emitPosition(position);
        _listen();
      },
    );
  }

  void _listen() {
    _subscription = _watchPosition(const NoParams()).listen(
      (Either<Failure, GeoPosition> result) {
        result.fold(
          (Failure failure) => emit(
            state.copyWith(status: LocationStatus.failure, failure: failure),
          ),
          _emitPosition,
        );
      },
    );
  }

  void _emitPosition(GeoPosition position) {
    emit(
      state.copyWith(
        status: LocationStatus.ready,
        position: position,
        clearFailure: true,
      ),
    );
  }

  void markCentered() => emit(state.copyWith(hasCentered: true));

  void setFollowUser({required bool follow}) =>
      emit(state.copyWith(followUser: follow));

  Future<void> recenter() async {
    if (state.position == null) {
      await locate();
      return;
    }
    setFollowUser(follow: true);
  }

  Future<void> openSettingsFor(Failure failure) async {
    await _openLocationSettings(failure);
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}