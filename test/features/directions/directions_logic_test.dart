import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/directions/data/repositories/osrm_directions_repository.dart';
import 'package:smart_travel_journal/features/directions/domain/entities/route_info.dart';
import 'package:smart_travel_journal/features/directions/domain/external_directions.dart';
import 'package:smart_travel_journal/features/directions/domain/repositories/directions_repository.dart';
import 'package:smart_travel_journal/features/directions/domain/usecases/get_route.dart';
import 'package:smart_travel_journal/features/directions/presentation/directions_format.dart';

const LatLng a = LatLng(10.853, 106.640);
const LatLng b = LatLng(10.860, 106.650);

Map<String, Object> okJson() => <String, Object>{
      'code': 'Ok',
      'routes': <Object>[
        <String, Object>{
          'distance': 1234.5,
          'duration': 900.2,
          'geometry': <String, Object>{
            'type': 'LineString',
            'coordinates': <Object>[
              <double>[106.640, 10.853],
              <double>[106.650, 10.860],
            ],
          },
        },
      ],
    };

class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this.step);

  final Object step; // ResponseBody hoặc DioExceptionType
  final List<String> urls = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    urls.add(options.uri.toString());
    final Object s = step;
    if (s is DioExceptionType) throw DioException(requestOptions: options, type: s);
    return s as ResponseBody;
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(Object body, int code) => ResponseBody.fromString(
      jsonEncode(body),
      code,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );

Future<Either<Failure, RouteInfo>> route(ScriptedAdapter adapter,
    {TravelMode mode = TravelMode.walking}) {
  final Dio dio = Dio()..httpClientAdapter = adapter;
  return OsrmDirectionsRepository(dio).getRoute(from: a, to: b, mode: mode);
}

String msg(Either<Failure, RouteInfo> r) => r.fold((Failure f) => f.message, (_) => 'ok');

class FakeRepo implements DirectionsRepository {
  int calls = 0;

  @override
  Future<Either<Failure, RouteInfo>> getRoute({
    required LatLng from,
    required LatLng to,
    required TravelMode mode,
  }) async {
    calls++;
    return const Right<Failure, RouteInfo>(
        RouteInfo(points: <LatLng>[a, b], distanceM: 1, durationS: 1));
  }
}

void main() {
  group('parseOsrmRoute', () {
    test('đảo [kinh độ, vĩ độ] của GeoJSON thành LatLng(vĩ độ, kinh độ)', () {
      final RouteInfo r = parseOsrmRoute(okJson());
      expect(r.points.first, a);
      expect(r.points.last, b);
      expect(r.distanceM, 1234.5);
      expect(r.durationS, 900.2);
    });

    test('sai cấu trúc: FormatException', () {
      for (final Object? bad in <Object?>[
        null,
        'x',
        <String, Object>{},
        <String, Object>{'routes': <Object>[]},
        <String, Object>{
          'routes': <Object>[
            <String, Object>{
              'distance': 1,
              'duration': 1,
              'geometry': <String, Object>{
                'coordinates': <Object>[
                  <double>[1, 2],
                ],
              },
            },
          ],
        },
      ]) {
        expect(() => parseOsrmRoute(bad), throwsFormatException);
      }
    });
  });

  group('OsrmDirectionsRepository', () {
    test('thành công: dùng đúng tiền tố phương tiện và thứ tự kinh độ,vĩ độ', () async {
      final ScriptedAdapter ad = ScriptedAdapter(json(okJson(), 200));
      final Either<Failure, RouteInfo> r = await route(ad);
      expect(r.isRight(), isTrue);
      expect(ad.urls.single, contains('/routed-foot/'));
      expect(ad.urls.single, contains('106.640000,10.853000;106.650000,10.860000'));
    });

    test('mỗi phương tiện dùng một tiền tố riêng', () async {
      for (final MapEntry<TravelMode, String> e in <TravelMode, String>{
        TravelMode.motorbike: 'routed-car',
        TravelMode.driving: 'routed-car',
      }.entries) {
        final ScriptedAdapter ad = ScriptedAdapter(json(okJson(), 200));
        await route(ad, mode: e.key);
        expect(ad.urls.single, contains(e.value));
      }
    });

    test('NoRoute (HTTP 200): báo không có đường đi', () async {
      final r = await route(ScriptedAdapter(json(<String, Object>{'code': 'NoRoute'}, 200)));
      expect(msg(r), 'Không tìm thấy đường đi tới địa điểm này');
    });

    test('NoSegment (HTTP 400): báo không có đường đi', () async {
      final r = await route(ScriptedAdapter(json(<String, Object>{'code': 'NoSegment'}, 400)));
      expect(msg(r), 'Không tìm thấy đường đi tới địa điểm này');
    });

    test('hết thời gian chờ: NetworkFailure', () async {
      final r = await route(ScriptedAdapter(DioExceptionType.receiveTimeout));
      expect(r.fold((Failure f) => f is NetworkFailure, (_) => false), isTrue);
    });

    test('429: máy chủ bận', () async {
      final r = await route(ScriptedAdapter(ResponseBody.fromString('', 429)));
      expect(msg(r), 'Máy chủ chỉ đường đang bận, thử lại sau');
    });

    test('200 sai cấu trúc: dữ liệu không hợp lệ', () async {
      final r = await route(ScriptedAdapter(json(<String, Object>{'code': 'Ok'}, 200)));
      expect(msg(r), 'Dữ liệu chỉ đường không hợp lệ');
    });
  });

  group('GetRoute', () {
    test('quá gần điểm đến: không gọi máy chủ', () async {
      final FakeRepo repo = FakeRepo();
      final r = await GetRoute(repo)(const GetRouteParams(from: a, to: LatLng(10.85301, 106.64001)));
      expect(msg(r), 'Bạn đang ở ngay địa điểm này');
      expect(repo.calls, 0);
    });

    test('đủ xa: chuyển cho repository', () async {
      final FakeRepo repo = FakeRepo();
      final r = await GetRoute(repo)(const GetRouteParams(from: a, to: b));
      expect(r.isRight(), isTrue);
      expect(repo.calls, 1);
    });
  });

  test('liên kết Google Maps: đích, loại phương tiện, không có điểm xuất phát', () {
    final Uri u = googleMapsDirectionsUri(b, mode: TravelMode.motorbike);
    expect(u.host, 'www.google.com');
    expect(u.queryParameters['api'], '1');
    expect(u.queryParameters['destination'], '10.860000,106.650000');
    expect(u.queryParameters['travelmode'], 'two-wheeler');
    expect(u.queryParameters.containsKey('origin'), isFalse);
  });

  test('formatDuration', () {
    expect(formatTravelDuration(20), 'dưới 1 phút');
    expect(formatTravelDuration(25 * 60), '25 phút');
    expect(formatTravelDuration(60 * 60), '1 giờ');
    expect(formatTravelDuration(95 * 60), '1 giờ 35 phút');
  });
}