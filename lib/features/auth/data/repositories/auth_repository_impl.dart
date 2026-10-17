import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/storage/token_storage.dart';
import '../../../../core/utils/either_x.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/local_user_data.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_profile_store.dart';
import '../datasources/auth_remote_data_source.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required AuthRemoteDataSource remote,
    required TokenStorage tokens,
    required AuthProfileStore profile,
    required LocalUserData localData,
  })  : _remote = remote,
        _tokens = tokens,
        _profile = profile,
        _localData = localData;

  final AuthRemoteDataSource _remote;
  final TokenStorage _tokens;
  final AuthProfileStore _profile;
  final LocalUserData _localData;

  @override
  Future<Either<Failure, AuthUser>> register({
    required String email,
    required String password,
    String? displayName,
  }) async =>
      _signIn(await _remote.register(
        email: email,
        password: password,
        displayName: displayName,
      ));

  @override
  Future<Either<Failure, AuthUser>> login({
    required String email,
    required String password,
  }) async =>
      _signIn(await _remote.login(email: email, password: password));

  Future<Either<Failure, AuthUser>> _signIn(
    Either<Failure, AuthSession> result,
  ) async {
    final AuthSession? session = result.rightOrNull;
    if (session == null) return Left<Failure, AuthUser>(result.leftOrNull!);

    try {
      final AuthUser? previous = await _profile.read();
      if (previous != null && previous.id != session.user.id) {
        await _localData.wipe();
      }
      await _tokens.save(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      );
      await _profile.save(session.user);
    } on HiveError catch (e) {
      return Left<Failure, AuthUser>(
        CacheFailure('Không lưu được phiên đăng nhập: ${e.message}'),
      );
    }
    return Right<Failure, AuthUser>(session.user);
  }

  @override
  Future<AuthUser?> currentUser() async {
    if (await _tokens.readAccessToken() == null) return null;
    return _profile.read();
  }

  @override
  Future<Either<Failure, AuthUser>> refreshProfile() async {
    final Either<Failure, AuthUser> r = await _remote.me();
    final AuthUser? user = r.rightOrNull;
    if (user == null) return r;
    try {
      await _profile.save(user);
    } on HiveError catch (e) {
      return Left<Failure, AuthUser>(
        CacheFailure('Không lưu được thông tin người dùng: ${e.message}'),
      );
    }
    return Right<Failure, AuthUser>(user);
  }

  @override
  Future<Either<Failure, Unit>> logout() async {
    try {
      await _tokens.clear();
      await _localData.wipe();
      await _profile.clear();
      return const Right<Failure, Unit>(unit);
    } on HiveError catch (e) {
      return Left<Failure, Unit>(
        CacheFailure('Không xóa hết được dữ liệu: ${e.message}'),
      );
    }
  }

  @override
  Future<int> unsyncedCount() => _localData.unsyncedCount();

  @override
  Stream<bool> watchSession() => _tokens.watchHasSession();
}