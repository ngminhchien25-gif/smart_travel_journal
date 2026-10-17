import 'package:dio/dio.dart';

import '../error/failures.dart';

String? serverDetail(dynamic data) {
  if (data is Map) {
    final Object? d = data['detail'];
    if (d is String) return d;
  }
  return null;
}

Failure failureFromDio(
  DioException e, {
  Failure? Function(int status, String? detail)? onStatus,
}) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
      return const NetworkFailure('Không kết nối được máy chủ');
    case DioExceptionType.badResponse:
      final int status = e.response?.statusCode ?? 0;
      return onStatus?.call(status, serverDetail(e.response?.data)) ??
          _byStatus(status);
    default:
      return const ServerFailure('Không gọi được máy chủ');
  }
}

Failure _byStatus(int status) {
  if (status == 401) return const ServerFailure('Phiên đăng nhập không hợp lệ');
  if (status == 429 || status == 503 || status == 504) {
    return const ServerFailure('Máy chủ đang bận, thử lại sau');
  }
  if (status >= 500) return ServerFailure('Lỗi máy chủ ($status)');
  return ServerFailure('Máy chủ từ chối yêu cầu ($status)');
}