import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/places/data/datasources/overpass_data_source.dart';
import 'package:smart_travel_journal/features/places/data/models/place_model.dart';

import '../../../helpers/fake_http_adapter.dart';

const LatLng center = LatLng(10.777, 106.701);

Map<String, dynamic> cafe(int id) => <String, dynamic>{
      'type': 'node',
      'id': id,
      'lat': 10.777,
      'lon': 106.701,
      'tags': <String, dynamic>{'amenity': 'cafe', 'name': 'Cà phê $id'},
    };

Future<Either<Failure, List<PlaceModel>>> fetch(FakeHttpAdapter adapter) =>
    OverpassDataSource(
      dioWith(adapter, baseUrl: 'https://overpass-api.de/api/interpreter'),
      clock: () => DateTime.utc(2026, 10, 11),
    ).fetchNearby(center: center, radiusM: 600);

Failure left(Either<Failure, List<PlaceModel>> r) =>
    r.fold<Failure>((Failure f) => f, (_) => fail('Mong đợi Left'));

void main() {
  group('overpassRuntimeError', () {
    test('nhận ra lỗi truy vấn trong trường remark', () {
      expect(
        overpassRuntimeError(<String, dynamic>{
          'elements': <Object>[],
          'remark': 'runtime error: Query timed out in "query" at line 5 after 21 seconds.',
        }),
        contains('timed out'),
      );
    });

    test('không có remark hoặc remark không phải lỗi: null', () {
      expect(overpassRuntimeError(<String, dynamic>{'elements': <Object>[]}), isNull);
      expect(overpassRuntimeError(<String, dynamic>{'remark': 'ghi chú khác'}), isNull);
      expect(overpassRuntimeError('x'), isNull);
    });
  });

  test('thành công: gửi truy vấn dạng form và đọc địa điểm', () async {
    final FakeHttpAdapter adapter = FakeHttpAdapter((_) => jsonBody(<String, dynamic>{
          'elements': <Object>[cafe(1), cafe(2)],
        }));

    final Either<Failure, List<PlaceModel>> r = await fetch(adapter);

    expect(r.getOrElse((_) => <PlaceModel>[]).map((PlaceModel m) => m.id),
        <String>['node/1', 'node/2']);
    final Map<dynamic, dynamic> sent =
        adapter.lastRequest!.data as Map<dynamic, dynamic>;
    expect(sent['data'], contains('around:600,10.77700,106.70100'));
    expect(adapter.lastRequest!.contentType, contains('x-www-form-urlencoded'));
  });

  test('200 kèm lỗi runtime trong remark: là lỗi, KHÔNG phải "vùng trống"', () async {
    final Failure f = left(await fetch(FakeHttpAdapter(
      (_) => jsonBody(<String, dynamic>{
        'elements': <Object>[],
        'remark': 'runtime error: Query ran out of memory',
      }),
    )));

    expect(f, isA<ServerFailure>());
    expect(f.message, contains('quá tải'));
  });

  test('danh sách rỗng hợp lệ (không có remark): Right rỗng', () async {
    final Either<Failure, List<PlaceModel>> r = await fetch(
      FakeHttpAdapter((_) => jsonBody(<String, dynamic>{'elements': <Object>[]})),
    );

    expect(r.isRight(), isTrue);
    expect(r.fold((_) => <PlaceModel>[], (List<PlaceModel> l) => l), isEmpty);
  });

  test('429/503/504: máy chủ đang bận', () async {
    for (final int code in <int>[429, 503, 504]) {
      final Failure f = left(await fetch(
        FakeHttpAdapter((_) => jsonBody(<String, dynamic>{}, status: code)),
      ));
      expect(f, isA<ServerFailure>(), reason: '$code');
      expect(f.message, contains('đang bận'), reason: '$code');
    }
  });

  test('không kết nối được: NetworkFailure', () async {
    final Failure f = left(await fetch(FakeHttpAdapter(
      (RequestOptions o) =>
          throw DioException(requestOptions: o, type: DioExceptionType.connectionError),
    )));
    expect(f, isA<NetworkFailure>());
  });

  test('phản hồi sai cấu trúc: ServerFailure', () async {
    final Failure f = left(await fetch(
      FakeHttpAdapter((_) => jsonBody(<String, dynamic>{'khong_co_elements': 1})),
    ));
    expect(f, isA<ServerFailure>());
  });
}