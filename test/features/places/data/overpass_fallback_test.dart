import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/places/data/datasources/overpass_data_source.dart';

const String primary = 'https://primary.test/api/interpreter';
const String mirror = 'https://mirror.test/api/interpreter';

/// Mỗi lần gọi lấy một bước theo thứ tự: ResponseBody hoặc DioExceptionType.
class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this.steps);

  final List<Object> steps;
  final List<String> urls = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    urls.add(options.uri.toString());
    final Object step = steps[urls.length - 1];
    if (step is DioExceptionType) {
      throw DioException(requestOptions: options, type: step);
    }
    return step as ResponseBody;
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody ok() => ResponseBody.fromString(
      jsonEncode(<String, Object>{
        'elements': <Object>[
          <String, Object>{
            'type': 'node',
            'id': 1,
            'lat': 10.853,
            'lon': 106.640,
            'tags': <String, String>{'name': 'Quán A', 'amenity': 'cafe'},
          },
        ],
      }),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );

ResponseBody status(int code) => ResponseBody.fromString('', code);

Future<({bool ok, int places})> run(
  ScriptedAdapter adapter, {
  List<String> fallbacks = const <String>[],
  bool retryPrimary = false,
}) async {
  final Dio dio = Dio(BaseOptions(baseUrl: primary))..httpClientAdapter = adapter;
  final OverpassDataSource ds = OverpassDataSource(
    dio,
    fallbackEndpoints: fallbacks,
    retryPrimaryOnce: retryPrimary,
  );
  final r = await ds.fetchNearby(center: const LatLng(10.853, 106.640), radiusM: 600);
  return r.fold(
    (_) => (ok: false, places: 0),
    (List<Object?> l) => (ok: true, places: l.length),
  );
}

void main() {
  test('502 ở máy chủ chính: chuyển sang máy chủ dự phòng', () async {
    final ScriptedAdapter a = ScriptedAdapter(<Object>[status(502), ok()]);
    final r = await run(a, fallbacks: <String>[mirror]);
    expect(r.ok, isTrue);
    expect(r.places, 1);
    expect(a.urls, <String>[primary, mirror]);
  });

  test('máy chủ chính thành công: không gọi máy chủ dự phòng', () async {
    final ScriptedAdapter a = ScriptedAdapter(<Object>[ok()]);
    final r = await run(a, fallbacks: <String>[mirror]);
    expect(r.ok, isTrue);
    expect(a.urls, <String>[primary]);
  });

  test('hết thời gian chờ: thử lại chính máy chủ chính một lần', () async {
    final ScriptedAdapter a =
        ScriptedAdapter(<Object>[DioExceptionType.receiveTimeout, ok()]);
    final r = await run(a, retryPrimary: true);
    expect(r.ok, isTrue);
    expect(a.urls, <String>[primary, primary]);
  });

  test('mọi máy chủ đều lỗi: trả lỗi sau khi thử hết', () async {
    final ScriptedAdapter a = ScriptedAdapter(<Object>[status(503), status(502)]);
    final r = await run(a, fallbacks: <String>[mirror]);
    expect(r.ok, isFalse);
    expect(a.urls.length, 2);
  });

  test('mặc định không có dự phòng: đúng một lần gọi', () async {
    final ScriptedAdapter a = ScriptedAdapter(<Object>[status(502)]);
    final r = await run(a);
    expect(r.ok, isFalse);
    expect(a.urls.length, 1);
  });

  test('404 là lỗi không tạm thời: không thử lại', () async {
    final ScriptedAdapter a = ScriptedAdapter(<Object>[status(404)]);
    final r = await run(a, fallbacks: <String>[mirror]);
    expect(r.ok, isFalse);
    expect(a.urls.length, 1);
  });

  test('200 nhưng sai cấu trúc: không thử lại', () async {
    final ScriptedAdapter a = ScriptedAdapter(<Object>[
      ResponseBody.fromString('{}', 200, headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      }),
    ]);
    final r = await run(a, fallbacks: <String>[mirror]);
    expect(r.ok, isFalse);
    expect(a.urls.length, 1);
  });
}