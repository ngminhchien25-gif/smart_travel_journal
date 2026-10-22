import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../entities/route_info.dart';

abstract interface class DirectionsRepository {
  Future<Either<Failure, RouteInfo>> getRoute({
    required LatLng from,
    required LatLng to,
    required TravelMode mode,
  });
}