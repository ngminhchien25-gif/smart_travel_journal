import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../auth_validator.dart';
import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

class LoginParams extends Equatable {
  const LoginParams({required this.email, required this.password});

  final String email;
  final String password;

  @override
  List<Object?> get props => <Object?>[email, password];
}

class Login implements UseCase<AuthUser, LoginParams> {
  const Login(this._repository);

  final AuthRepository _repository;

  @override
  Future<Either<Failure, AuthUser>> call(LoginParams p) async {
    final Failure? invalid =
        AuthValidator.validateLogin(email: p.email, password: p.password);
    if (invalid != null) return Left<Failure, AuthUser>(invalid);
    return _repository.login(email: p.email.trim(), password: p.password);
  }
}