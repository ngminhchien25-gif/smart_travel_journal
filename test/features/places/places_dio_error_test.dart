import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/places/data/places_dio_error.dart';

DioException err(DioExceptionType type, {int? status}) {
  final RequestOptions o = RequestOptions(path: '/x');
  return DioException(
    requestOptions: o,
    type: type,
    response: status == null ? null : Response<Object?>(requestOptions: o, statusCode: status),
  );
}

void main() {
  test('mất mạng và quá thời gian đều là lỗi mạng', () {
    for (final DioExceptionType t in <DioExceptionType>[
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
      DioExceptionType.connectionError,
    ]) {
      expect(mapPlacesDioError(err(t)), isA<NetworkFailure>(), reason: '$t');
    }
  });

  test('401: báo cần đăng nhập', () {
    final Failure f = mapPlacesDioError(err(DioExceptionType.badResponse, status: 401));

    expect(f, isA<ServerFailure>());
    expect(f.message, contains('đăng nhập'));
  });

  test('mã lỗi khác: kèm số mã', () {
    final Failure f = mapPlacesDioError(err(DioExceptionType.badResponse, status: 503));

    expect(f, isA<ServerFailure>());
    expect(f.message, contains('503'));
  });

  test('lỗi khác: lỗi máy chủ không xác định', () {
    expect(mapPlacesDioError(err(DioExceptionType.cancel)), isA<ServerFailure>());
    expect(mapPlacesDioError(err(DioExceptionType.unknown)), isA<ServerFailure>());
  });
}
