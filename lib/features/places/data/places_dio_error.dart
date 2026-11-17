import 'package:dio/dio.dart';

import '../../../core/error/failures.dart';

/// Chuyển lỗi Dio của các lời gọi API địa điểm (sự kiện, tìm kiếm, ảnh) thành Failure.
Failure mapPlacesDioError(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
      return const NetworkFailure('Không có kết nối mạng');
    case DioExceptionType.badResponse:
      final int? code = e.response?.statusCode;
      if (code == 401) return const ServerFailure('Cần đăng nhập');
      return ServerFailure('Lỗi máy chủ (${code ?? '?'})');
    default:
      return const ServerFailure('Lỗi không xác định');
  }
}
