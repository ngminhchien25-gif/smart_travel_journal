import 'package:fpdart/fpdart.dart';

import '../../../../core/error/error_handler.dart';
import '../../../../core/error/failures.dart';
import '../../domain/entities/geo_position.dart';
import '../../domain/repositories/location_repository.dart';
import '../datasources/location_data_source.dart';

class LocationRepositoryImpl implements LocationRepository {
  const LocationRepositoryImpl(this._dataSource);

  final LocationDataSource _dataSource;

  @override
  Future<Either<Failure, GeoPosition>> getCurrentPosition() {
    return guardAsync<GeoPosition>(_dataSource.getCurrentPosition);
  }

  @override
  Stream<Either<Failure, GeoPosition>> watchPosition() async* {
    try {
      await for (final GeoPosition position in _dataSource.watchPosition()) {
        yield Right<Failure, GeoPosition>(position);
      }
    } catch (error) {
      yield Left<Failure, GeoPosition>(mapExceptionToFailure(error));
    }
  }

  @override
  Future<Either<Failure, bool>> openSettings({required bool appSettings}) {
    return guardAsync<bool>(
      appSettings
          ? _dataSource.openAppSettings
          : _dataSource.openLocationSettings,
    );
  }
}