import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../../domain/entities/place.dart';
import '../../domain/repositories/ai_recommender.dart';
import '../ai_config.dart';

Map<String, dynamic> buildAiRequestBody(AiContext c) => <String, dynamic>{
      'hour': c.hour,
      'time_slot': c.slot.name,
      'profile': c.profile == null
          ? null
          : <String, double>{
              for (final e in c.profile!.entries)
                e.key.id: double.parse(e.value.toStringAsFixed(3)),
            },
      'places': <Map<String, dynamic>>[
        for (final PlaceDistance pd in c.places)
          <String, dynamic>{
            'id': pd.place.id,
            'name': pd.place.name,
            'category': pd.place.category.id,
            'distance_m': pd.distanceM.round(),
          },
      ],
      'top_k': c.topK,
    };

List<AiPick> parseAiResponse(dynamic json) {
  if (json is! Map || json['items'] is! List) {
    throw const FormatException('Phản hồi AI thiếu "items"');
  }
  final List<AiPick> out = <AiPick>[];
  for (final Object? i in json['items'] as List<dynamic>) {
    if (i is! Map) continue;
    final Object? id = i['place_id'];
    final Object? score = i['score'];
    final Object? reason = i['reason'];
    if (id is! String || score is! num || reason is! String) continue;
    out.add(AiPick(placeId: id, score: score.toDouble(), reason: reason));
  }
  return out;
}

class AiRecommenderImpl implements AiRecommender {
  AiRecommenderImpl(this._dio, this._config);

  final Dio _dio;
  final AiConfig _config;

  @override
  Future<Either<Failure, List<AiPick>>> recommend(AiContext context) async {
    if (!_config.isConfigured) {
      return const Left<Failure, List<AiPick>>(
        ValidationFailure('Chưa cấu hình máy chủ AI (AI_PROXY_URL, AI_APP_KEY)'),
      );
    }
    try {
      final Response<dynamic> res = await _dio.post<dynamic>(
        '${_config.normalizedBaseUrl}/ai/recommend',
        data: buildAiRequestBody(context),
        options: Options(headers: <String, String>{'X-App-Key': _config.appKey}),
      );
      return Right<Failure, List<AiPick>>(parseAiResponse(res.data));
    } on DioException catch (e) {
      return Left<Failure, List<AiPick>>(_map(e));
    } on FormatException {
      return const Left<Failure, List<AiPick>>(
        ServerFailure('Phản hồi AI không hợp lệ'),
      );
    }
  }

  Failure _map(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return const NetworkFailure('Không kết nối được máy chủ AI');
      case DioExceptionType.badResponse:
        switch (e.response?.statusCode) {
          case 401:
            return const ServerFailure('Khóa ứng dụng AI không hợp lệ');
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