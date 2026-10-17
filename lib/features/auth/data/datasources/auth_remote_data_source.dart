import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/auth_interceptor.dart';
import '../../../../core/network/dio_failure.dart';
import '../../domain/entities/auth_user.dart';

class AuthSession extends Equatable {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final AuthUser user;

  @override
  List<Object?> get props => <Object?>[accessToken, refreshToken, user];
}

AuthUser parseAuthUser(dynamic json) {
  if (json is! Map || json['id'] is! String || json['email'] is! String) {
    throw const FormatException('Thông tin người dùng không hợp lệ');
  }
  final Object? name = json['display_name'];
  return AuthUser(
    id: json['id'] as String,
    email: json['email'] as String,
    displayName: name is String ? name : null,
  );
}

AuthSession parseAuthSession(dynamic json) {
  if (json is! Map ||
      json['access_token'] is! String ||
      json['refresh_token'] is! String) {
    throw const FormatException('Phản hồi đăng nhập không hợp lệ');
  }
  return AuthSession(
    accessToken: json['access_token'] as String,
    refreshToken: json['refresh_token'] as String,
    user: parseAuthUser(json['user']),
  );
}

abstract interface class AuthRemoteDataSource {
  Future<Either<Failure, AuthSession>> register({
    required String email,
    required String password,
    String? displayName,
  });

  Future<Either<Failure, AuthSession>> login({
    required String email,
    required String password,
  });

  Future<Either<Failure, AuthUser>> me();
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  AuthRemoteDataSourceImpl(this._dio);

  final Dio _dio;

  static final Options _noAuth =
      Options(extra: <String, dynamic>{AuthInterceptor.skipAuthKey: true});

  @override
  Future<Either<Failure, AuthSession>> register({
    required String email,
    required String password,
    String? displayName,
  }) =>
      _session('/auth/register', <String, dynamic>{
        'email': email,
        'password': password,
        if (displayName != null) 'display_name': displayName,
      });

  @override
  Future<Either<Failure, AuthSession>> login({
    required String email,
    required String password,
  }) =>
      _session('/auth/login', <String, dynamic>{
        'email': email,
        'password': password,
      });

  Future<Either<Failure, AuthSession>> _session(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final Response<dynamic> res =
          await _dio.post<dynamic>(path, data: body, options: _noAuth);
      return Right<Failure, AuthSession>(parseAuthSession(res.data));
    } on DioException catch (e) {
      return Left<Failure, AuthSession>(
        failureFromDio(e, onStatus: _credentialFailure),
      );
    } on FormatException {
      return const Left<Failure, AuthSession>(
        ServerFailure('Phản hồi máy chủ không hợp lệ'),
      );
    }
  }

  @override
  Future<Either<Failure, AuthUser>> me() async {
    try {
      final Response<dynamic> res = await _dio.get<dynamic>('/auth/me');
      return Right<Failure, AuthUser>(parseAuthUser(res.data));
    } on DioException catch (e) {
      return Left<Failure, AuthUser>(failureFromDio(e));
    } on FormatException {
      return const Left<Failure, AuthUser>(
        ServerFailure('Phản hồi máy chủ không hợp lệ'),
      );
    }
  }
}

Failure? _credentialFailure(int status, String? detail) {
  switch (status) {
    case 401:
      return ValidationFailure(detail ?? 'Email hoặc mật khẩu không đúng');
    case 409:
      return ValidationFailure(detail ?? 'Email đã được đăng ký');
    case 422:
      return const ValidationFailure('Thông tin không hợp lệ');
    default:
      return null;
  }
}