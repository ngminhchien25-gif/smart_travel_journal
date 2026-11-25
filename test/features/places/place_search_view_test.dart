import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/places/data/intent_search_service.dart';
import 'package:smart_travel_journal/features/places/domain/entities/search_intent.dart';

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
  PlaceAskAiFn? askAi;
  final List<String> searched = <String>[];
  final List<(String, int)> logged = <(String, int)>[];
  final List<(String, int, SearchIntent)> aiLogged = <(String, int, SearchIntent)>[];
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
                  askAi: p.askAi,
                  onSelectPlace: p.selected.add,
                  onSearched: (String q, int n) => p.logged.add((q, n)),
                  onAiSearched: (String q, int n, SearchIntent i) => p.aiLogged.add((q, n, i)),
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

  // ------------------------------------------------------------------ tìm theo ý định bằng AI
  group('Hỏi AI', () {
    final IntentSearchResult aiResult = IntentSearchResult(
      intent: const SearchIntent(
        categories: <NoteCategory>{NoteCategory.food},
        keywords: <String>['pizza'],
        quality: true,
        summary: 'Bạn tìm pizza ngon',
      ),
      hits: <IntentHit>[
        IntentHit(place: place('1', 'Pizza House', NoteCategory.food), score: 0.8, distanceM: 400, myRating: 5),
        IntentHit(place: place('2', 'Quán Cơm', NoteCategory.food), score: 0.5, distanceM: 900),
      ],
    );
    final Finder askChip = find.byKey(const ValueKey<String>('place_search_ask_ai'));

    Future<Either<Failure, IntentSearchResult>> okAi(String q) async =>
        Right<Failure, IntentSearchResult>(aiResult);

    testWidgets('nút chỉ hiện khi có askAi và câu tìm từ 3 ký tự; có nhắc không gửi vị trí', (WidgetTester tester) async {
      final Probe none = Probe();
      await open(tester, none);
      await type(tester, 'quan an');
      expect(askChip, findsNothing); // không có askAi
      await unmount(tester);

      final Probe p = Probe()..askAi = okAi;
      await open(tester, p);
      await type(tester, 'ab');
      expect(askChip, findsNothing);
      await type(tester, 'quan an');
      expect(askChip, findsOneWidget);
      expect(find.byKey(const ValueKey<String>('place_search_ai_privacy')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('bấm: hiện đang xử lý, rồi tóm tắt AI hiểu và danh sách xếp hạng', (WidgetTester tester) async {
      final Completer<Either<Failure, IntentSearchResult>> gate = Completer<Either<Failure, IntentSearchResult>>();
      final Probe p = Probe()..askAi = (String q) => gate.future;
      await open(tester, p);
      await type(tester, 'quan an');

      await tester.tap(askChip);
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('place_search_ai_loading')), findsOneWidget);

      gate.complete(Right<Failure, IntentSearchResult>(aiResult));
      await tester.pump();

      expect(find.text('AI hiểu: Bạn tìm pizza ngon'), findsOneWidget);
      expect(find.text('Pizza House'), findsOneWidget);
      expect(find.textContaining('bạn chấm 5★'), findsOneWidget);
      expect(find.text('Nhà thờ Đức Bà'), findsNothing); // danh sách theo tên được thay
      expect(askChip, findsNothing);
      await unmount(tester);
    });

    testWidgets('lần tìm được ghi MỘT lần kèm ý định, không ghi thêm lần tìm theo tên', (WidgetTester tester) async {
      final Probe p = Probe()..askAi = okAi;
      await open(tester, p);
      await type(tester, 'quan an');

      await tester.tap(askChip);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));

      expect(p.logged, isEmpty);
      expect(p.aiLogged, hasLength(1));
      expect(p.aiLogged.single.$1, 'quan an');
      expect(p.aiLogged.single.$2, 2);
      expect(p.aiLogged.single.$3, aiResult.intent);
      await unmount(tester);
    });

    testWidgets('AI lỗi: hiện lỗi và nút thử lại; lần tìm theo tên vẫn được ghi một lần', (WidgetTester tester) async {
      int calls = 0;
      final Probe p = Probe()
        ..askAi = (String q) async => calls++ == 0
            ? const Left<Failure, IntentSearchResult>(ServerFailure('Dịch vụ AI trả lỗi'))
            : Right<Failure, IntentSearchResult>(aiResult);
      await open(tester, p);
      await type(tester, 'quan an');

      await tester.tap(askChip);
      await tester.pump();

      expect(find.text('Dịch vụ AI trả lỗi'), findsOneWidget);
      expect(p.logged, <(String, int)>[('quan an', 2)]);
      expect(p.aiLogged, isEmpty);

      await tester.tap(askChip); // cùng khóa: nút "Thử lại"
      await tester.pump();

      expect(find.text('AI hiểu: Bạn tìm pizza ngon'), findsOneWidget);
      expect(p.aiLogged, hasLength(1));
      await unmount(tester);
    });

    testWidgets('"Về kết quả theo tên" quay lại danh sách theo tên', (WidgetTester tester) async {
      final Probe p = Probe()..askAi = okAi;
      await open(tester, p);
      await type(tester, 'quan an');
      await tester.tap(askChip);
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey<String>('place_search_back')));
      await tester.pump();

      expect(find.text('Nhà thờ Đức Bà'), findsOneWidget);
      expect(find.text('Pizza House'), findsNothing);
      expect(askChip, findsOneWidget);
      await unmount(tester);
    });

    testWidgets('gõ câu khác sau khi có kết quả AI: về danh sách theo tên', (WidgetTester tester) async {
      final Probe p = Probe()..askAi = okAi;
      await open(tester, p);
      await type(tester, 'quan an');
      await tester.tap(askChip);
      await tester.pump();

      await type(tester, 'quan cafe');

      expect(find.text('AI hiểu: Bạn tìm pizza ngon'), findsNothing);
      expect(find.text('Nhà thờ Đức Bà'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('kết quả AI về sau khi người dùng đã đổi câu tìm bị bỏ qua', (WidgetTester tester) async {
      final Completer<Either<Failure, IntentSearchResult>> gate = Completer<Either<Failure, IntentSearchResult>>();
      final Probe p = Probe()..askAi = (String q) => gate.future;
      await open(tester, p);
      await type(tester, 'quan an');
      await tester.tap(askChip);
      await tester.pump();

      await type(tester, 'quan cafe');
      gate.complete(Right<Failure, IntentSearchResult>(aiResult));
      await tester.pump();

      expect(find.text('AI hiểu: Bạn tìm pizza ngon'), findsNothing);
      expect(p.aiLogged, isEmpty);
      await unmount(tester);
    });

    testWidgets('bấm kết quả AI: chọn địa điểm, lý do nêu điều AI hiểu', (WidgetTester tester) async {
      final Probe p = Probe()..askAi = okAi;
      await open(tester, p);
      await type(tester, 'quan an');
      await tester.tap(askChip);
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey<String>('intent_hit_1')));
      await tester.pumpAndSettle();

      expect(p.selected.single.place.id, '1');
      expect(p.selected.single.score, 0);
      expect(p.selected.single.distanceM, 400);
      expect(p.selected.single.reason, contains('quan an'));
      expect(p.selected.single.reason, contains('AI hiểu: Bạn tìm pizza ngon'));
      expect(p.clicked, <String>['1']);
      await unmount(tester);
    });

    testWidgets('muốn nơi chất lượng mà chưa ai chấm điểm: nói rõ chưa có dữ liệu', (WidgetTester tester) async {
      final IntentSearchResult unrated = IntentSearchResult(
        intent: aiResult.intent,
        hits: <IntentHit>[IntentHit(place: place('2', 'Quán Cơm', NoteCategory.food), score: 0.5, distanceM: 900)],
      );
      final Probe p = Probe()..askAi = (String q) async => Right<Failure, IntentSearchResult>(unrated);
      await open(tester, p);
      await type(tester, 'quan an');
      await tester.tap(askChip);
      await tester.pump();

      expect(find.textContaining('Chưa có dữ liệu đánh giá chất lượng'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('đã có nơi được chấm điểm: ghi chú chung về cách xếp hạng', (WidgetTester tester) async {
      final Probe p = Probe()..askAi = okAi;
      await open(tester, p);
      await type(tester, 'quan an');
      await tester.tap(askChip);
      await tester.pump();

      expect(find.textContaining('Chưa có dữ liệu đánh giá chất lượng'), findsNothing);
      expect(find.textContaining('chạy trên máy bạn'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('AI không có nơi nào phù hợp: báo rõ', (WidgetTester tester) async {
      final IntentSearchResult none = IntentSearchResult(intent: aiResult.intent, hits: const <IntentHit>[]);
      final Probe p = Probe()..askAi = (String q) async => Right<Failure, IntentSearchResult>(none);
      await open(tester, p);
      await type(tester, 'quan an');
      await tester.tap(askChip);
      await tester.pump();

      expect(find.byKey(const ValueKey<String>('place_search_ai_empty')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('không có kết quả theo tên: gợi ý bấm Hỏi AI', (WidgetTester tester) async {
      final Probe p = Probe()
        ..askAi = okAi
        ..hits = const <SearchHit>[];
      await open(tester, p);

      await type(tester, 'dia diem hen ho');

      expect(find.textContaining('Hỏi AI'), findsWidgets);
      expect(find.byKey(const ValueKey<String>('place_search_empty')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('đóng ô khi AI còn đang chạy: vẫn ghi lần tìm theo tên, kết quả về sau bị bỏ', (WidgetTester tester) async {
      final Completer<Either<Failure, IntentSearchResult>> gate = Completer<Either<Failure, IntentSearchResult>>();
      final Probe p = Probe()..askAi = (String q) => gate.future;
      await open(tester, p);
      await type(tester, 'quan an');
      await tester.tap(askChip);
      await tester.pump();

      Navigator.of(tester.element(find.byType(PlaceSearchView))).pop();
      await tester.pumpAndSettle();
      gate.complete(Right<Failure, IntentSearchResult>(aiResult));
      await tester.pump();

      expect(p.logged, <(String, int)>[('quan an', 2)]);
      expect(p.aiLogged, isEmpty);
      await unmount(tester);
    });
  });
}
