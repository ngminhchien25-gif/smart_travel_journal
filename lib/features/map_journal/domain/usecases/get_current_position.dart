import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/geo_position.dart';
import '../repositories/location_repository.dart';

class GetCurrentPosition implements UseCase<GeoPosition, NoParams> {
  const GetCurrentPosition(this._repository);

  final LocationRepository _repository;

  @override
  Future<Either<Failure, GeoPosition>> call(NoParams params) =>
      _repository.getCurrentPosition();
}