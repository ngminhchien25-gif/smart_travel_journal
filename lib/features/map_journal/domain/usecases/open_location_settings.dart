import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../repositories/location_repository.dart';

class OpenLocationSettings implements UseCase<bool, Failure> {
  const OpenLocationSettings(this._repository);

  final LocationRepository _repository;

  @override
  Future<Either<Failure, bool>> call(Failure failure) {
    return _repository.openSettings(
      appSettings: failure is! LocationServiceDisabledFailure,
    );
  }
}