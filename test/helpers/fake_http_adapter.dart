import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

class FakeHttpAdapter implements HttpClientAdapter {
  FakeHttpAdapter(this.respond);

  final FutureOr<ResponseBody> Function(RequestOptions options) respond;
  RequestOptions? lastRequest;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    lastRequest = options;
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object json, {int status = 200}) => ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );

Dio dioWith(FakeHttpAdapter adapter, {String baseUrl = ''}) =>
    Dio(BaseOptions(baseUrl: baseUrl))..httpClientAdapter = adapter;