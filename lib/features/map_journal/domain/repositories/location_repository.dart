import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../entities/geo_position.dart';

abstract interface class LocationRepository {
  Future<Either<Failure, GeoPosition>> getCurrentPosition();

  Stream<Either<Failure, GeoPosition>> watchPosition();

  Future<Either<Failure, bool>> openSettings({required bool appSettings});
}