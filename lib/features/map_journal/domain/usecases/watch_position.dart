import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/geo_position.dart';
import '../repositories/location_repository.dart';

class WatchPosition implements StreamUseCase<GeoPosition, NoParams> {
  const WatchPosition(this._repository);

  static const double maxAccuracyMeters = 50;

  final LocationRepository _repository;

  @override
  Stream<Either<Failure, GeoPosition>> call(NoParams params) {
    return _repository.watchPosition().where(
          (Either<Failure, GeoPosition> result) => result.fold(
            (Failure _) => true, 
            (GeoPosition p) => p.accuracyMeters <= maxAccuracyMeters,
          ),
        );
  }
}