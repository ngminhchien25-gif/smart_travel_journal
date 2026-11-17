import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:smart_travel_journal/features/places/data/hive_place_event_store.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';

import '../../helpers/place_event_test_data.dart';

void main() {
  late Directory dir;
  late Box<String> events;
  late Box<String> searches;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('place_event_store_test');
    Hive.init(dir.path);
    events = await Hive.openBox<String>('events');
    searches = await Hive.openBox<String>('searches');
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  HivePlaceEventStore build({int maxPending = 2000}) =>
      HivePlaceEventStore(events: events, searches: searches, maxPending: maxPending);

  List<String> ids(List<PlaceEvent> l) => <String>[for (final PlaceEvent e in l) e.id];

  test('sự kiện được trả theo thời gian xảy ra, không theo thứ tự thêm vào', () async {
    final HivePlaceEventStore s = build();
    await s.addEvent(testEvent('c', ms: 3000));
    await s.addEvent(testEvent('a', ms: 1000));
    await s.addEvent(testEvent('b', ms: 2000));

    expect(ids(await s.pendingEvents(10)), <String>['a', 'b', 'c']);
  });

  test('giới hạn số mục trả về', () async {
    final HivePlaceEventStore s = build();
    for (int i = 0; i < 5; i++) {
      await s.addEvent(testEvent('e$i', ms: 1000 + i));
    }

    expect(ids(await s.pendingEvents(2)), <String>['e0', 'e1']);
  });

  test('nội dung đọc lại đúng như đã ghi', () async {
    final HivePlaceEventStore s = build();
    final PlaceEvent e = testEvent('a', ms: 5000, placeId: 'way/9', type: PlaceEventType.save);

    await s.addEvent(e);

    expect((await s.pendingEvents(1)).single, e);
  });

  test('xóa theo id, kể cả khi thời gian khác nhau', () async {
    final HivePlaceEventStore s = build();
    await s.addEvent(testEvent('a', ms: 1000));
    await s.addEvent(testEvent('b', ms: 2000));
    await s.addEvent(testEvent('c', ms: 3000));

    await s.removeEvents(<String>['a', 'c', 'khong-co']);

    expect(ids(await s.pendingEvents(10)), <String>['b']);
  });

  test('vượt giới hạn thì bỏ các mục cũ nhất, giữ mục mới', () async {
    final HivePlaceEventStore s = build(maxPending: 3);
    for (int i = 0; i < 5; i++) {
      await s.addEvent(testEvent('e$i', ms: 1000 + i));
    }

    expect(ids(await s.pendingEvents(10)), <String>['e2', 'e3', 'e4']);
  });

  test('mục hỏng bị xóa thay vì chặn hàng đợi', () async {
    final HivePlaceEventStore s = build();
    await events.put('000000000000001_hong', 'không phải json');
    await events.put('000000000000002_sai-dang', '{"x":1}');
    await s.addEvent(testEvent('tot', ms: 3000));

    expect(ids(await s.pendingEvents(10)), <String>['tot']);
    expect(events.length, 1);
  });

  test('tìm kiếm cũng sắp theo thời gian và xóa theo id', () async {
    final HivePlaceEventStore s = build();
    await s.addSearch(testSearch('s2', ms: 2000));
    await s.addSearch(testSearch('s1', ms: 1000));

    expect((await s.pendingSearches(10)).map((PlaceSearchEvent e) => e.id), <String>['s1', 's2']);

    await s.removeSearches(<String>['s1']);

    expect((await s.pendingSearches(10)).map((PlaceSearchEvent e) => e.id), <String>['s2']);
  });

  test('clear xóa cả sự kiện và tìm kiếm', () async {
    final HivePlaceEventStore s = build();
    await s.addEvent(testEvent('a'));
    await s.addSearch(testSearch('s'));

    await s.clear();

    expect(await s.pendingEvents(10), isEmpty);
    expect(await s.pendingSearches(10), isEmpty);
  });
}
