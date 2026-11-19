import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/core/di/injection_container.dart';
import 'package:smart_travel_journal/features/insights/presentation/screens/privacy_screen.dart';
import 'package:smart_travel_journal/features/places/data/place_event_uploader.dart';
import 'package:smart_travel_journal/features/places/domain/place_event_logger.dart';

import '../../helpers/place_event_test_data.dart';

Future<void> pumpTall(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(700, 4000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: ListView(children: const <Widget>[HistoryControls()])),
  ));
}

void main() {
  late FakeSettings settings;
  late MemoryEventStore store;
  late FakeApi api;

  void register({bool offline = false}) {
    settings = FakeSettings();
    store = MemoryEventStore()
      ..events.add(testEvent('a'))
      ..searches.add(testSearch('s'));
    api = FakeApi((RequestOptions o) {
      if (offline) throw connectionError(o);
      return jsonBody(<String, Object?>{'place_events': 1, 'search_events': 1});
    });
    sl
      ..registerSingleton<PlaceEventSettings>(settings)
      ..registerSingleton<PlaceEventUploader>(PlaceEventUploader(dio: api.dio, store: store));
  }

  setUp(() async => sl.reset());
  tearDown(() async => sl.reset());

  testWidgets('chưa đăng ký dịch vụ: không hiện mục lịch sử', (WidgetTester tester) async {
    await pumpTall(tester);

    expect(find.text('Lịch sử sử dụng'), findsNothing);
  });

  testWidgets('công tắc lưu câu tìm: mặc định bật, tắt thì được ghi nhớ', (WidgetTester tester) async {
    register();
    await pumpTall(tester);

    final Finder tile = find.byKey(const ValueKey<String>('privacy_upload_search'));
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);

    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(settings.upload, isFalse);
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
  });

  testWidgets('xóa lịch sử: hủy thì không làm gì; xác nhận thì xóa trên máy và máy chủ', (WidgetTester tester) async {
    register();
    await pumpTall(tester);

    await tester.tap(find.byKey(const ValueKey<String>('privacy_clear_history')));
    await tester.pumpAndSettle();
    expect(find.text('Xóa lịch sử?'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(api.requests, isEmpty);
    expect(store.events, hasLength(1));

    await tester.tap(find.byKey(const ValueKey<String>('privacy_clear_history')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('confirm_clear_history')));
    await tester.pumpAndSettle();

    expect(api.requests.single.method, 'DELETE');
    expect(api.requests.single.path, '/places/history');
    expect(store.events, isEmpty);
    expect(store.searches, isEmpty);
    expect(find.text('Đã xóa lịch sử.'), findsOneWidget);
  });

  testWidgets('máy chủ không với tới được: báo rõ nhưng dữ liệu trên máy vẫn bị xóa', (WidgetTester tester) async {
    register(offline: true);
    await pumpTall(tester);

    await tester.tap(find.byKey(const ValueKey<String>('privacy_clear_history')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('confirm_clear_history')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Chưa xóa được trên máy chủ'), findsOneWidget);
    expect(store.events, isEmpty);
  });
}
