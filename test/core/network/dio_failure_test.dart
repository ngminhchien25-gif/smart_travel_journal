import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/core/network/dio_failure.dart';

DioException badResponse(int status, [dynamic data]) {
  final RequestOptions o = RequestOptions(path: '/x');
  return DioException(
    requestOptions: o,
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(requestOptions: o, statusCode: status, data: data),
  );
}

DioException ofType(DioExceptionType t) =>
    DioException(requestOptions: RequestOptions(path: '/x'), type: t);

void main() {
  group('serverDetail', () {
    test('lấy chuỗi detail', () {
      expect(serverDetail(<String, dynamic>{'detail': 'Email đã được đăng ký'}),
          'Email đã được đăng ký');
    });

    test('detail là danh sách (lỗi 422), thiếu detail hoặc sai kiểu: null', () {
      expect(serverDetail(<String, dynamic>{'detail': <Object>[1]}), isNull);
      expect(serverDetail(<String, dynamic>{}), isNull);
      expect(serverDetail('x'), isNull);
      expect(serverDetail(null), isNull);
    });
  });

  group('failureFromDio', () {
    test('lỗi kết nối và hết thời gian: NetworkFailure', () {
      for (final DioExceptionType t in <DioExceptionType>[
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.connectionError,
      ]) {
        expect(failureFromDio(ofType(t)), isA<NetworkFailure>(), reason: '$t');
      }
    });

    test('kiểu lỗi khác (hủy...): ServerFailure', () {
      expect(failureFromDio(ofType(DioExceptionType.cancel)), isA<ServerFailure>());
    });

    test('mã mặc định', () {
      expect(failureFromDio(badResponse(401)).message, 'Phiên đăng nhập không hợp lệ');
      for (final int c in <int>[429, 503, 504]) {
        expect(failureFromDio(badResponse(c)).message, contains('đang bận'), reason: '$c');
      }
      expect(failureFromDio(badResponse(500)).message, contains('500'));
      expect(failureFromDio(badResponse(422)).message, contains('422'));
      expect(failureFromDio(badResponse(500)), isA<ServerFailure>());
    });

    test('onStatus được ưu tiên và nhận detail của máy chủ', () {
      final Failure f = failureFromDio(
        badResponse(409, <String, dynamic>{'detail': 'Email đã được đăng ký'}),
        onStatus: (int s, String? d) =>
            s == 409 ? ValidationFailure(d ?? 'x') : null,
      );
      expect(f, isA<ValidationFailure>());
      expect(f.message, 'Email đã được đăng ký');
    });

    test('onStatus trả null: dùng cách dịch mặc định', () {
      final Failure f = failureFromDio(
        badResponse(503),
        onStatus: (int s, String? d) => null,
      );
      expect(f.message, contains('đang bận'));
    });
  });
}