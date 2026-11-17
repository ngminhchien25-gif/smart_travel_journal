import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';
import 'package:smart_travel_journal/features/places/domain/place_event_logger.dart';
import 'package:smart_travel_journal/features/places/domain/repositories/place_event_store.dart';

/// Hàng đợi trong bộ nhớ, dùng thay cho Hive trong test.
class MemoryEventStore implements PlaceEventStore {
  final List<PlaceEvent> events = <PlaceEvent>[];
  final List<PlaceSearchEvent> searches = <PlaceSearchEvent>[];

  @override
  Future<void> addEvent(PlaceEvent event) async => events.add(event);

  @override
  Future<List<PlaceEvent>> pendingEvents(int limit) async => events.take(limit).toList();

  @override
  Future<void> removeEvents(Iterable<String> ids) async {
    final Set<String> wanted = ids.toSet();
    events.removeWhere((PlaceEvent e) => wanted.contains(e.id));
  }

  @override
  Future<void> addSearch(PlaceSearchEvent event) async => searches.add(event);

  @override
  Future<List<PlaceSearchEvent>> pendingSearches(int limit) async =>
      searches.take(limit).toList();

  @override
  Future<void> removeSearches(Iterable<String> ids) async {
    final Set<String> wanted = ids.toSet();
    searches.removeWhere((PlaceSearchEvent e) => wanted.contains(e.id));
  }

  @override
  Future<void> clear() async {
    events.clear();
    searches.clear();
  }
}

class FakeSettings implements PlaceEventSettings {
  FakeSettings({this.upload = true});

  bool upload;

  @override
  bool get uploadSearchText => upload;

  @override
  Future<void> setUploadSearchText(bool value) async => upload = value;
}

ResponseBody jsonBody(Object? body, {int status = 200}) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );

/// Dio giả: mọi yêu cầu đi qua [handler] (có thể trả lời chậm, hoặc ném DioException).
class FakeApi {
  FakeApi(this.handler) {
    dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = _FakeAdapter(this);
  }

  final FutureOr<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = <RequestOptions>[];
  late final Dio dio;

  List<RequestOptions> to(String path) =>
      requests.where((RequestOptions r) => r.path == path).toList();
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._api);

  final FakeApi _api;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    _api.requests.add(options);
    return await _api.handler(options);
  }

  @override
  void close({bool force = false}) {}
}

DioException connectionError(RequestOptions options) => DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      error: 'khong co mang',
    );

PlaceEvent testEvent(String id, {int ms = 1000, String placeId = 'node/1', PlaceEventType type = PlaceEventType.open}) =>
    PlaceEvent(
      id: id,
      placeId: placeId,
      type: type,
      occurredAt: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    );

PlaceSearchEvent testSearch(String id, {int ms = 1000, String query = 'nhà thờ'}) =>
    PlaceSearchEvent(
      id: id,
      query: query,
      resultCount: 3,
      occurredAt: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    );
