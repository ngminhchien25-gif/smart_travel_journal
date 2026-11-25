import 'package:dio/dio.dart';

import '../../../core/error/failures.dart';

/// Chuyển lỗi Dio của các lời gọi API địa điểm (sự kiện, tìm kiếm, ảnh, tìm theo ý định) thành Failure.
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
      if (code == 429) {
        return const ServerFailure('Bạn thao tác quá nhanh, hãy thử lại sau ít phút');
      }
      // Máy chủ trả "detail" là một câu tiếng Việt dễ hiểu (ví dụ "Dịch vụ AI trả lỗi"); lỗi kiểm tra dữ liệu thì
      // "detail" là danh sách nên không dùng.
      final Object? data = e.response?.data;
      if (data is Map && data['detail'] is String && (data['detail'] as String).trim().isNotEmpty) {
        return ServerFailure((data['detail'] as String).trim());
      }
      return ServerFailure('Lỗi máy chủ (${code ?? '?'})');
    default:
      return const ServerFailure('Lỗi không xác định');
  }
}
