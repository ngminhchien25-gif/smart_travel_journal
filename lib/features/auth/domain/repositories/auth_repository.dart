import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../entities/auth_user.dart';

abstract interface class AuthRepository {
  Future<Either<Failure, AuthUser>> register({
    required String email,
    required String password,
    String? displayName,
  });

  Future<Either<Failure, AuthUser>> login({
    required String email,
    required String password,
  });

  Future<AuthUser?> currentUser();

  Future<Either<Failure, AuthUser>> refreshProfile();

  Future<Either<Failure, Unit>> logout();

  Future<int> unsyncedCount();

  Stream<bool> watchSession();
}