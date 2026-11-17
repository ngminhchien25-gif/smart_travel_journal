import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/core/utils/either_x.dart';
import 'package:smart_travel_journal/features/places/data/place_event_uploader.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';

import '../../helpers/place_event_test_data.dart';

List<String> sentIds(RequestOptions o) => <String>[
      for (final Object? e in (o.data as Map<String, Object?>)['events']! as List<Object?>)
        (e! as Map<String, Object?>)['id']! as String,
    ];

void main() {
  late MemoryEventStore store;

  setUp(() => store = MemoryEventStore());

  PlaceEventUploader build(FakeApi api, {int batchSize = 100}) =>
      PlaceEventUploader(dio: api.dio, store: store, batchSize: batchSize);

  test('hàng đợi trống: không gửi gì', () async {
    final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{}));

    final r = await build(api).flush();

    expect(r.rightOrNull, const UploadReport());
    expect(api.requests, isEmpty);
  });

  test('gửi một lô rồi xóa khỏi hàng đợi', () async {
    store.events.addAll(<PlaceEvent>[testEvent('a'), testEvent('b', ms: 2000)]);
    final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{'accepted': 2, 'skipped': 0}));

    final r = await build(api).flush();

    expect(r.rightOrNull, const UploadReport(events: 2));
    expect(store.events, isEmpty);
    expect(api.requests, hasLength(1));
    expect(api.requests.single.path, '/places/events');
    expect(sentIds(api.requests.single), <String>['a', 'b']);
  });

  test('chia theo kích thước lô', () async {
    for (int i = 0; i < 5; i++) {
      store.events.add(testEvent('e$i', ms: 1000 + i));
    }
    final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{}));

    final r = await build(api, batchSize: 2).flush();

    expect(r.rightOrNull?.events, 5);
    expect(api.to('/places/events').map(sentIds).toList(), <List<String>>[
      <String>['e0', 'e1'], <String>['e2', 'e3'], <String>['e4'],
    ]);
  });

  test('chưa đăng nhập (401): giữ nguyên hàng đợi và báo lỗi', () async {
    store.events.add(testEvent('a'));
    store.searches.add(testSearch('s'));
    final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{}, status: 401));

    final r = await build(api).flush();

    expect(r.isLeft(), isTrue);
    expect(store.events, hasLength(1));
    expect(store.searches, hasLength(1));
    expect(api.requests, hasLength(1)); // không thử tiếp phần tìm kiếm
  });

  test('mất mạng: giữ hàng đợi, báo lỗi mạng', () async {
    store.events.add(testEvent('a'));
    final FakeApi api = FakeApi((RequestOptions o) => throw connectionError(o));

    final r = await build(api).flush();

    expect(r.leftOrNull, isA<NetworkFailure>());
    expect(store.events, hasLength(1));
  });

  test('một sự kiện hỏng trong lô: tách ra bỏ riêng, các sự kiện tốt vẫn được gửi', () async {
    store.events.addAll(<PlaceEvent>[testEvent('a'), testEvent('bad', ms: 2000), testEvent('c', ms: 3000)]);
    final FakeApi api = FakeApi((RequestOptions o) {
      final List<String> ids = sentIds(o);
      return jsonBody(<String, Object?>{}, status: ids.length > 1 || ids.single == 'bad' ? 422 : 200);
    });

    final r = await build(api).flush();

    expect(r.rightOrNull, const UploadReport(events: 2, dropped: 1));
    expect(store.events, isEmpty);
    expect(api.requests, hasLength(4)); // một lô bị từ chối rồi ba lần gửi riêng
  });

  test('lỗi tạm thời khi gửi riêng: dừng và giữ các sự kiện chưa gửi', () async {
    store.events.addAll(<PlaceEvent>[testEvent('a'), testEvent('b', ms: 2000), testEvent('c', ms: 3000)]);
    final FakeApi api = FakeApi((RequestOptions o) {
      final List<String> ids = sentIds(o);
      if (ids.length > 1) return jsonBody(<String, Object?>{}, status: 422);
      return jsonBody(<String, Object?>{}, status: ids.single == 'b' ? 500 : 200);
    });

    final r = await build(api).flush();

    expect(r.isLeft(), isTrue);
    expect(store.events.map((PlaceEvent e) => e.id), <String>['b', 'c']);
  });

  test('gửi từng lần tìm kiếm rồi xóa; lần bị từ chối thì bỏ', () async {
    store.searches.addAll(<PlaceSearchEvent>[testSearch('ok'), testSearch('xau', ms: 2000)]);
    final FakeApi api = FakeApi((RequestOptions o) {
      final Map<String, Object?> body = o.data as Map<String, Object?>;
      return jsonBody(<String, Object?>{}, status: body['id'] == 'xau' ? 422 : 200);
    });

    final r = await build(api).flush();

    expect(r.rightOrNull, const UploadReport(searches: 1, dropped: 1));
    expect(store.searches, isEmpty);
    final Map<String, Object?> first = api.to('/places/search-events').first.data as Map<String, Object?>;
    expect(first['query'], 'nhà thờ');
    expect(first['result_count'], 3);
  });

  test('hai lần flush cùng lúc: lần sau không gửi trùng', () async {
    store.events.add(testEvent('a'));
    final Completer<void> gate = Completer<void>();
    final FakeApi api = FakeApi((_) async {
      await gate.future;
      return jsonBody(<String, Object?>{});
    });
    final PlaceEventUploader u = build(api);

    final first = u.flush();
    await pumpEventQueue();
    final second = await u.flush();
    gate.complete();
    final firstResult = await first;

    expect(second.rightOrNull, const UploadReport());
    expect(api.requests, hasLength(1));
    expect(firstResult.rightOrNull, const UploadReport(events: 1));
  });

  test('sau khi flush xong có thể flush lại', () async {
    final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{}));
    final PlaceEventUploader u = build(api);
    await u.flush();
    store.events.add(testEvent('a'));

    expect((await u.flush()).rightOrNull?.events, 1);
  });

  group('clearHistory', () {
    test('xóa hàng đợi trên máy rồi gọi DELETE trên máy chủ', () async {
      store.events.add(testEvent('a'));
      store.searches.add(testSearch('s'));
      final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{'place_events': 1, 'search_events': 1}));

      final r = await build(api).clearHistory();

      expect(r.isRight(), isTrue);
      expect(store.events, isEmpty);
      expect(store.searches, isEmpty);
      expect(api.requests.single.method, 'DELETE');
      expect(api.requests.single.path, '/places/history');
    });

    test('máy chủ không với tới được: báo lỗi nhưng hàng đợi trên máy vẫn bị xóa', () async {
      store.events.add(testEvent('a'));
      final FakeApi api = FakeApi((RequestOptions o) => throw connectionError(o));

      final r = await build(api).clearHistory();

      expect(r.leftOrNull, isA<NetworkFailure>());
      expect(store.events, isEmpty);
    });
  });
}
