import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

class NoAuthParams extends Equatable {
  const NoAuthParams();

  @override
  List<Object?> get props => <Object?>[];
}

class Logout implements UseCase<Unit, NoAuthParams> {
  const Logout(this._repository);

  final AuthRepository _repository;

  @override
  Future<Either<Failure, Unit>> call(NoAuthParams _) => _repository.logout();
}

class GetCurrentUser implements UseCase<AuthUser?, NoAuthParams> {
  const GetCurrentUser(this._repository);

  final AuthRepository _repository;

  @override
  Future<Either<Failure, AuthUser?>> call(NoAuthParams _) async =>
      Right<Failure, AuthUser?>(await _repository.currentUser());
}