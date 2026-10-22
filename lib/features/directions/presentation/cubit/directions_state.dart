import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/route_info.dart';

enum DirectionsStatus { idle, loading, success, failure }

class DirectionsState extends Equatable {
  const DirectionsState({
    this.status = DirectionsStatus.idle,
    this.mode = TravelMode.walking,
    this.destination,
    this.destinationName,
    this.route,
    this.errorMessage,
  });

  final DirectionsStatus status;
  final TravelMode mode;
  final LatLng? destination;
  final String? destinationName;
  final RouteInfo? route;
  final String? errorMessage;

  DirectionsState copyWith({
    DirectionsStatus? status,
    TravelMode? mode,
    RouteInfo? route,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DirectionsState(
      status: status ?? this.status,
      mode: mode ?? this.mode,
      destination: destination,
      destinationName: destinationName,
      route: route ?? this.route,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props =>
      <Object?>[status, mode, destination, destinationName, route, errorMessage];
}