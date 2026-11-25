import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';

import '../../../core/error/failures.dart';
import 'places_dio_error.dart';
import '../domain/entities/place_photo.dart';

class PlacePhotoRemote implements PlacePhotoSource, PlacePhotoCacheSource {
  PlacePhotoRemote(this._dio);

  final Dio _dio;

  @override
  Future<Either<Failure, PlacePhotosResult>> fetch(List<String> ids) =>
      _post(<String, Object?>{'ids': ids});

  /// Chỉ đọc ảnh đã có trên máy chủ (`cached_only: true`): không tìm ảnh mới, không có `pending`.
  @override
  Future<Either<Failure, PlacePhotosResult>> fetchCached(List<String> ids) =>
      _post(<String, Object?>{'ids': ids, 'cached_only': true});

  Future<Either<Failure, PlacePhotosResult>> _post(
    Map<String, Object?> body,
  ) async {
    try {
      final Response<Object?> res = await _dio.post<Object?>(
        '/places/photos',
        data: body,
      );
      final Object? data = res.data;
      if (data is! Map || data['photos'] is! Map) {
        return const Left<Failure, PlacePhotosResult>(
          ServerFailure('Phản hồi ảnh không hợp lệ'),
        );
      }
      final Map<String, PlacePhoto?> photos = <String, PlacePhoto?>{};
      (data['photos'] as Map).forEach((Object? key, Object? value) {
        if (key is String) photos[key] = PlacePhoto.tryFromJson(value);
      });
      final Object? pending = data['pending'];
      return Right<Failure, PlacePhotosResult>(
        PlacePhotosResult(
          photos: photos,
          pending: pending is List
              ? pending.whereType<String>().toList()
              : const <String>[],
          enabled: data['enabled'] != false,
        ),
      );
    } on DioException catch (e) {
      return Left<Failure, PlacePhotosResult>(mapPlacesDioError(e));
    }
  }
}
