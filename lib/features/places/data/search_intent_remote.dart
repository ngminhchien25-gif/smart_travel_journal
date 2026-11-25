import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';

import '../../../core/error/failures.dart';
import '../domain/entities/search_intent.dart';
import '../domain/repositories/search_intent_source.dart';
import 'places_dio_error.dart';

class SearchIntentRemote implements SearchIntentSource {
  SearchIntentRemote(this._dio);

  final Dio _dio;

  @override
  Future<Either<Failure, SearchIntent>> fetch(String query) async {
    try {
      final Response<Object?> res = await _dio.post<Object?>(
        '/ai/search-intent',
        data: <String, Object?>{'query': query},
        options: Options(receiveTimeout: const Duration(seconds: 45)),
      );
      final SearchIntent? intent = SearchIntent.tryFromJson(res.data);
      if (intent == null) {
        return const Left<Failure, SearchIntent>(
          ServerFailure('AI trả về kết quả không hợp lệ'),
        );
      }
      return Right<Failure, SearchIntent>(intent);
    } on DioException catch (e) {
      return Left<Failure, SearchIntent>(mapPlacesDioError(e));
    }
  }
}
