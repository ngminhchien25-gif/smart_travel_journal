import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';

import '../../../core/error/failures.dart';
import '../../places/data/ai_config.dart';
import '../domain/trip_narrative.dart';

TripNarrative parseNarrativeResponse(dynamic json) {
  if (json is! Map) throw const FormatException('Phản hồi AI không phải đối tượng');
  final Object? title = json['title'];
  final Object? summary = json['summary'];
  if (title is! String ||
      summary is! String ||
      title.trim().isEmpty ||
      summary.trim().isEmpty) {
    throw const FormatException('Phản hồi AI thiếu title hoặc summary');
  }
  return TripNarrative(
    title: title.trim(),
    summary: summary.trim(),
    source: NarrativeSource.ai,
  );
}

class AiTripNarratorImpl implements TripNarrator {
  AiTripNarratorImpl(this._dio, this._config);

  final Dio _dio;
  final AiConfig _config;

  @override
  Future<Either<Failure, TripNarrative>> narrate(DiaryRequest request) async {
    if (!_config.hasServer) {
      return const Left<Failure, TripNarrative>(
        ValidationFailure('Chưa cấu hình máy chủ AI (AI_PROXY_URL)'),
      );
    }
    try {
      final Response<dynamic> res = await _dio.post<dynamic>(
        '${_config.normalizedBaseUrl}/ai/diary',
        data: request.toJson(),
        options: Options(
          headers: <String, String>{if (_config.hasAppKey) 'X-App-Key': _config.appKey},
          receiveTimeout: const Duration(seconds: 45),
        ),
      );
      return Right<Failure, TripNarrative>(parseNarrativeResponse(res.data));
    } on DioException catch (e) {
      return Left<Failure, TripNarrative>(_map(e));
    } on FormatException {
      return const Left<Failure, TripNarrative>(
        ServerFailure('Phản hồi AI không hợp lệ'),
      );
    }
  }

  Failure _map(DioException e) {
    switch (e.type) {
      case DioExceptionType.receiveTimeout:
        return const NetworkFailure('Máy chủ AI phản hồi quá lâu');
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.connectionError:
        return const NetworkFailure('Không kết nối được máy chủ AI');
      case DioExceptionType.badResponse:
        switch (e.response?.statusCode) {
          case 401:
            return const ServerFailure('Cần đăng nhập để dùng AI');
          case 422:
            return const ServerFailure('Yêu cầu gửi AI không hợp lệ');
          case 502:
          case 503:
          case 504:
            return const ServerFailure('Dịch vụ AI tạm thời không khả dụng');
          default:
            return ServerFailure('Lỗi máy chủ AI (${e.response?.statusCode})');
        }
      default:
        return const ServerFailure('Không gọi được máy chủ AI');
    }
  }
}