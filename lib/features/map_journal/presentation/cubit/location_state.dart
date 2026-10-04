import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/geo_position.dart';

enum LocationStatus { initial, loading, ready, failure }

class LocationState extends Equatable {
  const LocationState({
    this.status = LocationStatus.initial,
    this.position,
    this.failure,
    this.followUser = true,
    this.hasCentered = false,
  });

  final LocationStatus status;
  final GeoPosition? position;
  final Failure? failure;

  final bool followUser;

  final bool hasCentered;

  LocationState copyWith({
    LocationStatus? status,
    GeoPosition? position,
    Failure? failure,
    bool clearFailure = false,
    bool? followUser,
    bool? hasCentered,
  }) {
    return LocationState(
      status: status ?? this.status,
      position: position ?? this.position,
      failure: clearFailure ? null : (failure ?? this.failure),
      followUser: followUser ?? this.followUser,
      hasCentered: hasCentered ?? this.hasCentered,
    );
  }

  @override
  List<Object?> get props =>
      <Object?>[status, position, failure, followUser, hasCentered];
}