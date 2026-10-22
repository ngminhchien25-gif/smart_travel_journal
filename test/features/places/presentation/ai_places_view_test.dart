import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/create_note.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_cubit.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_state.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/ai_places_cubit.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/ai_places_state.dart';
import 'package:smart_travel_journal/features/places/presentation/widgets/ai_places_view.dart';

class MockAiPlacesCubit extends MockCubit<AiPlacesState>
    implements AiPlacesCubit {}

class MockNotesCubit extends MockCubit<NotesState> implements NotesCubit {}

const LatLng spot = LatLng(10.7790, 106.7030);

AiSuggestion suggestion({
  String id = 'node/1',
  String name = 'Cà phê muối',
  NoteCategory category = NoteCategory.cafe,
  String? bestFor,
  String? tip,
  double score = 0.87,
}) =>
    AiSuggestion(
      bestFor: bestFor,
      tip: tip,
      place: Place(
        id: id,
        name: name,
        category: category,
        position: spot,
        fetchedAt: DateTime(2026, 10, 11),
      ),
      distanceM: 250,
      score: score,
      reason: 'Gần bạn và hợp buổi sáng',
      generatedAt: DateTime(2026, 10, 11, 8, 5),
    );

AiPlacesState successWith(List<AiSuggestion> items) =>
    AiPlacesState(status: AiPlacesStatus.success, items: items);

void main() {
  late MockAiPlacesCubit cubit;
  late MockNotesCubit notes;

  setUpAll(() {
    registerFallbackValue(const CreateNoteParams(
      title: 'x',
      category: NoteCategory.other,
      position: LatLng(0, 0),
    ));
  });

  setUp(() {
    cubit = MockAiPlacesCubit();
    when(() => cubit.generate()).thenAnswer((_) async {});
    when(() => cubit.generate(forceRefresh: true)).thenAnswer((_) async {});
    when(() => cubit.setRadius(any())).thenReturn(null);

    notes = MockNotesCubit();
    whenListen(notes, const Stream<NotesState>.empty(),
        initialState: const NotesState());
    when(() => notes.create(any())).thenAnswer((_) async => null);
  });

  Future<void> pumpView(
    WidgetTester tester,
    AiPlacesState state, {
    void Function(AiSuggestion)? onSelectPlace,
  }) async {
    whenListen(cubit, const Stream<AiPlacesState>.empty(), initialState: state);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    body: MultiBlocProvider(
                      providers: <BlocProvider<dynamic>>[
                        BlocProvider<AiPlacesCubit>.value(value: cubit),
                        BlocProvider<NotesCubit>.value(value: notes),
                      ],
                      child: AiPlacesView(onSelectPlace: onSelectPlace ?? (_) {}),
                    ),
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  ButtonStyleButton button(WidgetTester tester, String key) =>
      tester.widget<ButtonStyleButton>(find.byKey(ValueKey<String>(key)));

  group('các trạng thái', () {
    testWidgets('chờ: giải thích, nói rõ dữ liệu gửi đi, nút bấm gọi generate()',
        (tester) async {
      await pumpView(tester, const AiPlacesState());

      expect(find.textContaining('AI chọn trong các địa điểm thật'), findsOneWidget);
      expect(find.textContaining('không gửi vị trí'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('ai_generate')));
      verify(() => cubit.generate()).called(1);
    });

    testWidgets('đang chờ: hiện vòng xoay và thông báo', (tester) async {
      await pumpView(tester, const AiPlacesState(status: AiPlacesStatus.loading));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('AI đang chọn địa điểm...'), findsOneWidget);
    });

    testWidgets('lỗi: hiện thông báo, nút thử lại gọi generate()', (tester) async {
      await pumpView(
        tester,
        const AiPlacesState(
          status: AiPlacesStatus.failure,
          errorMessage: 'Chưa cấu hình máy chủ AI',
        ),
      );
      expect(find.text('Chưa cấu hình máy chủ AI'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('ai_retry')));
      verify(() => cubit.generate()).called(1);
    });

    testWidgets('kết quả rỗng: gợi ý tăng bán kính, nút làm mới bỏ qua cache',
        (tester) async {
      await pumpView(tester, successWith(const <AiSuggestion>[]));
      expect(find.textContaining('AI không tìm thấy địa điểm phù hợp'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('ai_refresh')));
      verify(() => cubit.generate(forceRefresh: true)).called(1);
    });
  });

  group('danh sách gợi ý', () {
    testWidgets('hiện tên, khoảng cách, điểm, lý do và lời nhắc về độ chính xác',
        (tester) async {
      await pumpView(tester, successWith(<AiSuggestion>[suggestion()]));

      expect(find.text('Cà phê muối'), findsOneWidget);
      expect(find.text('Cách 250 m'), findsOneWidget);
      expect(find.text('87%'), findsOneWidget);
      expect(find.text('Gần bạn và hợp buổi sáng'), findsOneWidget);
      expect(find.textContaining('có thể chưa chính xác'), findsOneWidget);
    });
        testWidgets('hiện "Phù hợp" và mẹo nếu AI có trả về', (tester) async {
      await pumpView(
        tester,
        successWith(<AiSuggestion>[suggestion(bestFor: 'nhóm bạn', tip: 'nên đến sớm')]),
      );

      expect(find.text('Phù hợp: nhóm bạn'), findsOneWidget);
      expect(find.text('nên đến sớm'), findsOneWidget);
    });

    testWidgets('nhiều danh mục: có tóm tắt và thanh lọc; chạm một loại chỉ còn loại đó',
        (tester) async {
      await pumpView(
        tester,
        successWith(<AiSuggestion>[
          suggestion(id: 'node/1', name: 'Quán cà phê A', score: 0.9),
          suggestion(
              id: 'node/2', name: 'Quán cơm B', category: NoteCategory.food, score: 0.6),
        ]),
      );
      expect(find.text('2 gợi ý: 1 cà phê, 1 ăn uống'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Tất cả'), findsOneWidget);
      expect(find.text('Quán cà phê A'), findsOneWidget);
      expect(find.text('Quán cơm B'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Ăn uống · 1'));
      await tester.pump();

      expect(find.text('Quán cà phê A'), findsNothing);
      expect(find.text('Quán cơm B'), findsOneWidget);
    });

    testWidgets('một danh mục: không hiện thanh lọc', (tester) async {
      await pumpView(tester, successWith(<AiSuggestion>[suggestion()]));
      expect(find.widgetWithText(ChoiceChip, 'Tất cả'), findsNothing);
    });
    testWidgets('cho biết thời điểm tạo, vì có thể là kết quả đã lưu', (tester) async {
      await pumpView(tester, successWith(<AiSuggestion>[suggestion()]));
      expect(find.text('Tạo lúc 08:05'), findsOneWidget);
    });

    testWidgets('nút làm mới gọi generate(forceRefresh: true)', (tester) async {
      await pumpView(tester, successWith(<AiSuggestion>[suggestion()]));

      await tester.tap(find.byKey(const ValueKey<String>('ai_refresh')));
      verify(() => cubit.generate(forceRefresh: true)).called(1);
    });

    testWidgets('chạm thẻ: đóng view và báo địa điểm được chọn', (tester) async {
      AiSuggestion? selected;
      await pumpView(
        tester,
        successWith(<AiSuggestion>[suggestion()]),
        onSelectPlace: (AiSuggestion s) => selected = s,
      );

      await tester.tap(find.byKey(const ValueKey<String>('ai_place_node/1')));
      await tester.pumpAndSettle();

      expect(selected?.place.position, spot);
      expect(find.text('Cà phê muối'), findsNothing); 
    });
    testWidgets('nút "Xem trên bản đồ": đóng view và báo địa điểm', (tester) async {
      AiSuggestion? selected;
      await pumpView(
        tester,
        successWith(<AiSuggestion>[suggestion()]),
        onSelectPlace: (AiSuggestion s) => selected = s,
      );

      await tester.tap(find.text('Xem trên bản đồ'));
      await tester.pumpAndSettle();

      expect(selected?.place.id, 'node/1');
    });
  });
  
  group('bán kính', () {
    testWidgets('hiện ba mức, mức hiện tại được chọn, chạm gọi setRadius',
        (tester) async {
      await pumpView(tester, const AiPlacesState());

      for (final String label in <String>['500 m', '1 km', '2 km']) {
        expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
      }
      expect(
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '1 km')).selected,
        isTrue,
      );

      await tester.tap(find.widgetWithText(ChoiceChip, '2 km'));
      verify(() => cubit.setRadius(2000)).called(1);
    });
  });

  group('lưu thành ghi chú', () {
    testWidgets('gọi NotesCubit.create với dữ liệu của địa điểm', (tester) async {
      await pumpView(tester, successWith(<AiSuggestion>[suggestion()]));

      await tester.tap(find.byKey(const ValueKey<String>('ai_save_node/1')));
      await tester.pump();

      final CreateNoteParams p =
          verify(() => notes.create(captureAny())).captured.single
              as CreateNoteParams;
      expect(p.title, 'Cà phê muối');
      expect(p.category, NoteCategory.cafe);
      expect(p.position, spot);
      expect(p.content, 'Gợi ý bởi AI: Gần bạn và hợp buổi sáng');
    });

    testWidgets('thành công: nút đổi thành "Đã lưu" và bị khóa, có thông báo',
        (tester) async {
      await pumpView(tester, successWith(<AiSuggestion>[suggestion()]));

      await tester.tap(find.byKey(const ValueKey<String>('ai_save_node/1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Đã lưu'), findsOneWidget);
      expect(button(tester, 'ai_save_node/1').onPressed, isNull);
      expect(find.text('Đã lưu "Cà phê muối" thành ghi chú'), findsOneWidget);
    });

    testWidgets('bấm lần hai sau khi đã lưu: không tạo ghi chú thứ hai', (tester) async {
      await pumpView(tester, successWith(<AiSuggestion>[suggestion()]));

      await tester.tap(find.byKey(const ValueKey<String>('ai_save_node/1')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('ai_save_node/1')),
          warnIfMissed: false);
      await tester.pump();

      verify(() => notes.create(any())).called(1);
    });

    testWidgets('lỗi: hiện thông báo lỗi, nút vẫn bấm được để thử lại',
        (tester) async {
      when(() => notes.create(any()))
          .thenAnswer((_) async => 'Không lưu được ghi chú');
      await pumpView(tester, successWith(<AiSuggestion>[suggestion()]));

      await tester.tap(find.byKey(const ValueKey<String>('ai_save_node/1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Không lưu được ghi chú'), findsOneWidget);
      expect(find.text('Lưu thành ghi chú'), findsOneWidget);
      expect(button(tester, 'ai_save_node/1').onPressed, isNotNull);
    });

    testWidgets('mỗi địa điểm có nút lưu riêng: lưu một nơi không khóa nơi kia',
        (tester) async {
      await pumpView(
        tester,
        successWith(<AiSuggestion>[
          suggestion(id: 'node/1', name: 'A'),
          suggestion(id: 'node/2', name: 'B'),
        ]),
      );

      await tester.tap(find.byKey(const ValueKey<String>('ai_save_node/1')));
      await tester.pump();

      expect(button(tester, 'ai_save_node/1').onPressed, isNull);
      expect(button(tester, 'ai_save_node/2').onPressed, isNotNull);
    });
  });
}