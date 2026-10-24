import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../entities/place.dart';

abstract class PlaceRepository {
  Future<Either<Failure, List<PlaceDistance>>> getPlacesNear(
    LatLng origin,
    double radiusM, {
    bool forceRefresh = false,
    bool cacheOnly = false,
  });
}