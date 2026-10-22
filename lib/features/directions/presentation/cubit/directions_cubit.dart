import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/route_info.dart';
import '../../domain/repositories/origin_provider.dart';
import '../../domain/usecases/get_route.dart';
import 'directions_state.dart';

class DirectionsCubit extends Cubit<DirectionsState> {
  DirectionsCubit({required GetRoute getRoute, required OriginProvider origin})
      : _getRoute = getRoute,
        _origin = origin,
        super(const DirectionsState());

  final GetRoute _getRoute;
  final OriginProvider _origin;

  int _requestId = 0;

  Future<void> routeTo(
    LatLng destination, {
    required String name,
    TravelMode? mode,
  }) async {
    final TravelMode m = mode ?? state.mode;
    final int id = ++_requestId;
    emit(DirectionsState(
      status: DirectionsStatus.loading,
      mode: m,
      destination: destination,
      destinationName: name,
    ));

    final LatLng? from = await _origin.currentPosition();
    if (isClosed || id != _requestId) return;
    if (from == null) {
      emit(state.copyWith(
        status: DirectionsStatus.failure,
        errorMessage:
            'Không xác định được vị trí hiện tại. Hãy bật GPS và cấp quyền vị trí.',
      ));
      return;
    }

    final result = await _getRoute(GetRouteParams(from: from, to: destination, mode: m));
    if (isClosed || id != _requestId) return;
    result.fold(
      (f) => emit(state.copyWith(
        status: DirectionsStatus.failure,
        errorMessage: f.message,
      )),
      (RouteInfo r) => emit(state.copyWith(
        status: DirectionsStatus.success,
        route: r,
        clearError: true,
      )),
    );
  }

  Future<void> setMode(TravelMode mode) async {
    final LatLng? destination = state.destination;
    if (destination == null) return;
    if (mode == state.mode && state.status != DirectionsStatus.failure) return;
    await routeTo(destination, name: state.destinationName ?? '', mode: mode);
  }

  void clear() {
    _requestId++;
    emit(DirectionsState(mode: state.mode));
  }
}