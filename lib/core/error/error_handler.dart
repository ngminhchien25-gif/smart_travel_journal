import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';

import 'exceptions.dart';
import 'failures.dart';

Future<Either<Failure, T>> guardAsync<T>(Future<T> Function() action) async {
  try {
    return Right<Failure, T>(await action());
  } catch (error) {
    return Left<Failure, T>(mapExceptionToFailure(error));
  }
}

Either<Failure, T> guardSync<T>(T Function() action) {
  try {
    return Right<Failure, T>(action());
  } catch (error) {
    return Left<Failure, T>(mapExceptionToFailure(error));
  }
}

Failure mapExceptionToFailure(Object error) {
  return switch (error) {
    DioException e => _mapDioException(e),
    ServerException e => ServerFailure(e.message, statusCode: e.statusCode),
    NetworkException e => NetworkFailure(e.message),
    UnauthorizedException _ => const UnauthorizedFailure(),
    CacheException e => CacheFailure(e.message),
    HiveError e => CacheFailure(e.message),
    LocationPermissionException e =>
      LocationPermissionFailure(permanentlyDenied: e.permanentlyDenied),
    LocationServiceDisabledException _ => const LocationServiceDisabledFailure(),
    _ => UnexpectedFailure(error.toString()),
  };
}

Failure _mapDioException(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
    case DioExceptionType.connectionError:
      return const NetworkFailure();
    case DioExceptionType.badResponse:
      final int? status = e.response?.statusCode;
      final String message = _extractServerMessage(e.response);
      if (status == 401) return const UnauthorizedFailure();
      if (status == 422) return ValidationFailure(message);
      return ServerFailure(message, statusCode: status);
    case DioExceptionType.cancel:
      return const UnexpectedFailure('Yêu cầu đã bị hủy.');
    case DioExceptionType.badCertificate:
      return const ServerFailure('Chứng chỉ bảo mật của máy chủ không hợp lệ.');
    case DioExceptionType.unknown:
      return e.error is Exception && e.response == null
          ? const NetworkFailure()
          : UnexpectedFailure(e.message ?? 'Lỗi mạng không xác định.');
  }
}

String _extractServerMessage(Response<dynamic>? response) {
  final dynamic data = response?.data;
  if (data is Map<String, dynamic>) {
    final dynamic detail = data['detail'] ?? data['message'];
    if (detail is String) return detail;
    if (detail is List && detail.isNotEmpty) {
      final dynamic first = detail.first;
      if (first is Map && first['msg'] is String) return first['msg'] as String;
    }
  }
  return 'Lỗi máy chủ (${response?.statusCode ?? 'không rõ'}).';
}