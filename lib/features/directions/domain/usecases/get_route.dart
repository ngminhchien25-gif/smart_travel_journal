import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/geo/geo_utils.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/route_info.dart';
import '../repositories/directions_repository.dart';

class GetRouteParams extends Equatable {
  const GetRouteParams({
    required this.from,
    required this.to,
    this.mode = TravelMode.walking,
  });

  final LatLng from;
  final LatLng to;
  final TravelMode mode;

  @override
  List<Object?> get props => <Object?>[from, to, mode];
}

class GetRoute implements UseCase<RouteInfo, GetRouteParams> {
  GetRoute(this._repository);

  static const double minDistanceM = 20;

  final DirectionsRepository _repository;

  @override
  Future<Either<Failure, RouteInfo>> call(GetRouteParams p) async {
    if (haversineM(p.from, p.to) < minDistanceM) {
      return const Left<Failure, RouteInfo>(
        ValidationFailure('Bạn đang ở ngay địa điểm này'),
      );
    }
    return _repository.getRoute(from: p.from, to: p.to, mode: p.mode);
  }
}