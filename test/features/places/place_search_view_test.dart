import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/place_search_index.dart';
import 'package:smart_travel_journal/features/places/presentation/widgets/place_search_view.dart';

Place place(String id, String name, NoteCategory c) => Place(
      id: id,
      name: name,
      category: c,
      position: const LatLng(10.78, 106.7),
      fetchedAt: DateTime.utc(2026, 11, 8),
    );

final List<SearchHit> twoHits = <SearchHit>[
  SearchHit(place: place('1', 'Nhà thờ Đức Bà', NoteCategory.other), score: 100, distanceM: 1500),
  SearchHit(place: place('2', 'Chợ Bến Thành', NoteCategory.food), score: 60),
];

class Probe {
  final List<String> searched = <String>[];
  final List<(String, int)> logged = <(String, int)>[];
  final List<String> clicked = <String>[];
  final List<AiSuggestion> selected = <AiSuggestion>[];
  List<SearchHit> hits = twoHits;

  List<SearchHit> search(String q) {
    searched.add(q);
    return hits;
  }
}

/// Mở ô tìm trong một bottom sheet thật, để bấm kết quả (Navigator.pop) chạy đúng như trong ứng dụng.
Future<void> open(WidgetTester tester, Probe p) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (BuildContext ctx) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => showModalBottomSheet<void>(
              context: ctx,
              isScrollControlled: true,
              builder: (_) => SizedBox(
                height: 520,
                child: PlaceSearchView(
                  search: p.search,
                  onSelectPlace: p.selected.add,
                  onSearched: (String q, int n) => p.logged.add((q, n)),
                  onResultTap: p.clicked.add,
                ),
              ),
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('mở'));
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const ValueKey<String>('place_search_field')), text);
  await tester.pump(const Duration(milliseconds: 300)); // quá độ trễ tìm (250 ms)
}

Future<void> unmount(WidgetTester tester) => tester.pumpWidget(const SizedBox());

void main() {
  testWidgets('chưa gõ: hiện hướng dẫn nhập', (WidgetTester tester) async {
    await open(tester, Probe());

    expect(find.byKey(const ValueKey<String>('place_search_hint')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('gõ: chỉ tìm sau độ trễ, hiện tên và khoảng cách', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);

    await tester.enterText(find.byKey(const ValueKey<String>('place_search_field')), 'nha tho');
    await tester.pump(const Duration(milliseconds: 100));
    expect(p.searched, isEmpty);

    await tester.pump(const Duration(milliseconds: 200));

    expect(p.searched, <String>['nha tho']);
    expect(find.text('Nhà thờ Đức Bà'), findsOneWidget);
    expect(find.text('Chợ Bến Thành'), findsOneWidget);
    expect(find.textContaining('cách'), findsOneWidget); // chỉ kết quả có khoảng cách
    await unmount(tester);
  });

  testWidgets('không có kết quả: báo rõ', (WidgetTester tester) async {
    final Probe p = Probe()..hits = const <SearchHit>[];
    await open(tester, p);

    await type(tester, 'pizza');

    expect(find.byKey(const ValueKey<String>('place_search_empty')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('câu tìm chỉ có khoảng trắng: coi như chưa gõ', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);

    await type(tester, '   ');

    expect(p.searched, isEmpty);
    expect(find.byKey(const ValueKey<String>('place_search_hint')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('bấm kết quả: đóng ô, chọn địa điểm, ghi nhận lần tìm một lần', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);
    await type(tester, 'nha tho');

    await tester.tap(find.byKey(const ValueKey<String>('search_hit_1')));
    await tester.pumpAndSettle();

    expect(p.selected.single.place.id, '1');
    expect(p.selected.single.score, 0); // không phải gợi ý của AI
    expect(p.selected.single.distanceM, 1500);
    expect(p.selected.single.reason, contains('nha tho'));
    expect(p.clicked, <String>['1']);
    expect(p.logged, <(String, int)>[('nha tho', 2)]);
    expect(find.byType(PlaceSearchView), findsNothing);
    await unmount(tester);
  });

  testWidgets('kết quả không có khoảng cách thì chọn được với khoảng cách 0', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);
    await type(tester, 'cho');

    await tester.tap(find.byKey(const ValueKey<String>('search_hit_2')));
    await tester.pumpAndSettle();

    expect(p.selected.single.distanceM, 0);
    await unmount(tester);
  });

  testWidgets('ngừng gõ đủ lâu thì ghi một lần; gõ tiếp thì ghi lần mới', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);

    await type(tester, 'nha');
    expect(p.logged, isEmpty); // chưa đủ lâu
    await tester.pump(const Duration(milliseconds: 1600));
    expect(p.logged, <(String, int)>[('nha', 2)]);

    await type(tester, 'nha tho');
    await tester.pump(const Duration(milliseconds: 1600));

    expect(p.logged, <(String, int)>[('nha', 2), ('nha tho', 2)]);
    await unmount(tester);
  });

  testWidgets('gõ dở từng chữ không ghi từng chữ', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);

    for (final String s in <String>['nh', 'nha', 'nha t', 'nha tho']) {
      await type(tester, s);
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.pump(const Duration(milliseconds: 1600));

    expect(p.logged, <(String, int)>[('nha tho', 2)]);
    await unmount(tester);
  });

  testWidgets('câu tìm một ký tự không được ghi', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);

    await type(tester, 'n');
    await tester.pump(const Duration(milliseconds: 1600));

    expect(p.logged, isEmpty);
    await unmount(tester);
  });

  testWidgets('đóng ô khi còn câu tìm chưa ghi: vẫn ghi', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);
    await type(tester, 'nha tho');

    Navigator.of(tester.element(find.byType(PlaceSearchView))).pop();
    await tester.pumpAndSettle();

    expect(p.logged, <(String, int)>[('nha tho', 2)]);
    expect(p.selected, isEmpty);
    await unmount(tester);
  });

  testWidgets('xóa hết chữ: trở về hướng dẫn và hủy lần ghi đang chờ', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);
    await type(tester, 'nha');

    await type(tester, '');
    await tester.pump(const Duration(milliseconds: 1600));

    expect(find.byKey(const ValueKey<String>('place_search_hint')), findsOneWidget);
    expect(p.logged, isEmpty);
    await unmount(tester);
  });

  testWidgets('bấm Enter tìm ngay và ghi nhận', (WidgetTester tester) async {
    final Probe p = Probe();
    await open(tester, p);

    await tester.enterText(find.byKey(const ValueKey<String>('place_search_field')), 'nha tho');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    expect(p.searched, <String>['nha tho']);
    expect(p.logged, <(String, int)>[('nha tho', 2)]);
    await unmount(tester);
  });
}
