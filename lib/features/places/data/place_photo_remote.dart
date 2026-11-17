import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';

import '../../../core/error/failures.dart';
import 'places_dio_error.dart';
import '../domain/entities/place_photo.dart';

class PlacePhotoRemote implements PlacePhotoSource {
  PlacePhotoRemote(this._dio);

  final Dio _dio;

  @override
  Future<Either<Failure, PlacePhotosResult>> fetch(List<String> ids) async {
    try {
      final Response<Object?> res = await _dio.post<Object?>(
        '/places/photos',
        data: <String, Object?>{'ids': ids},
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
      return Right<Failure, PlacePhotosResult>(PlacePhotosResult(
        photos: photos,
        pending: pending is List ? pending.whereType<String>().toList() : const <String>[],
        enabled: data['enabled'] != false,
      ));
    } on DioException catch (e) {
      return Left<Failure, PlacePhotosResult>(mapPlacesDioError(e));
    }
  }
}
