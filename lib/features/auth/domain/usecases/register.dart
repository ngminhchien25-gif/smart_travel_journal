import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../auth_validator.dart';
import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

class RegisterParams extends Equatable {
  const RegisterParams({
    required this.email,
    required this.password,
    this.displayName,
  });

  final String email;
  final String password;
  final String? displayName;

  @override
  List<Object?> get props => <Object?>[email, password, displayName];
}

class Register implements UseCase<AuthUser, RegisterParams> {
  const Register(this._repository);

  final AuthRepository _repository;

  @override
  Future<Either<Failure, AuthUser>> call(RegisterParams p) async {
    final Failure? invalid = AuthValidator.validateRegister(
      email: p.email,
      password: p.password,
      displayName: p.displayName,
    );
    if (invalid != null) return Left<Failure, AuthUser>(invalid);

    final String? name = p.displayName?.trim();
    return _repository.register(
      email: p.email.trim(),
      password: p.password,
      displayName: (name == null || name.isEmpty) ? null : name,
    );
  }
}