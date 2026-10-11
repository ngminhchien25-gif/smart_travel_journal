import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/recommendation.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/recommendation_reason.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/score_weights.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/time_slot.dart';
import 'package:smart_travel_journal/features/recommendation/presentation/cubit/recommendation_cubit.dart';
import 'package:smart_travel_journal/features/recommendation/presentation/cubit/recommendation_state.dart';
import 'package:smart_travel_journal/features/recommendation/presentation/widgets/recommendation_sheet.dart';

class MockRecommendationCubit extends MockCubit<RecommendationState>
    implements RecommendationCubit {}

const LatLng spot = LatLng(10.7790, 106.7030);

Recommendation rec({
  String id = 'n1',
  String title = 'Cà phê muối',
  ScoreWeights weights = const ScoreWeights(),
}) {
  final DateTime t = DateTime.utc(2026, 10, 5);
  return Recommendation(
    note: Note(
      id: id,
      title: title,
      category: NoteCategory.cafe,
      position: spot,
      createdAt: t,
      updatedAt: t,
    ),
    score: 0.8125,
    distanceM: 300,
    breakdown: ScoreBreakdown(
      distance: 0.75,
      category: 1,
      rating: 0.5,
      time: 1,
      weights: weights,
    ),
    reasons: const <RecommendationReason>[
      NearbyReason(300),
      FavoriteCategoryReason(NoteCategory.cafe),
      GoodTimeReason(TimeSlot.morning),
    ],
  );
}

void main() {
  late MockRecommendationCubit cubit;

  setUp(() {
    cubit = MockRecommendationCubit();
    when(() => cubit.setRadius(any())).thenAnswer((_) async {});
    when(() => cubit.retry()).thenAnswer((_) async {});
    when(() => cubit.dismiss(any())).thenAnswer((_) async => null);
  });

  Future<void> pumpSheet(
    WidgetTester tester,
    RecommendationState state, {
    void Function(LatLng)? onSelect,
  }) async {
    whenListen(cubit, const Stream<RecommendationState>.empty(),
        initialState: state);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    body: BlocProvider<RecommendationCubit>.value(
                      value: cubit,
                      child: RecommendationSheet(onSelect: onSelect ?? (_) {}),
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

  testWidgets('đang tải: hiện vòng xoay', (tester) async {
    await pumpSheet(tester, const RecommendationState());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('rỗng: hiện hướng dẫn', (tester) async {
    await pumpSheet(
      tester,
      const RecommendationState(status: RecommendationStatus.success),
    );
    expect(find.textContaining('Chưa có gợi ý quanh đây'), findsOneWidget);
  });

  testWidgets('lỗi: hiện thông báo, nút thử lại gọi retry()', (tester) async {
    await pumpSheet(
      tester,
      const RecommendationState(
        status: RecommendationStatus.failure,
        errorMessage: 'Không tải được',
      ),
    );
    expect(find.text('Không tải được'), findsOneWidget);

    await tester.tap(find.text('Thử lại'));
    verify(() => cubit.retry()).called(1);
  });

  testWidgets('có dữ liệu: tên, điểm phần trăm và các lý do', (tester) async {
    await pumpSheet(
      tester,
      RecommendationState(
        status: RecommendationStatus.success,
        items: <Recommendation>[rec()],
      ),
    );

    expect(find.text('Cà phê muối'), findsOneWidget);
    expect(find.text('81%'), findsOneWidget);
    expect(find.text('Cách 300 m'), findsOneWidget);
    expect(find.text('Bạn hay ghi chú cà phê'), findsOneWidget);
    expect(find.text('Hợp buổi sáng'), findsOneWidget);
  });

  testWidgets('chip bán kính hiển thị bốn mức, chạm gọi setRadius', (tester) async {
    await pumpSheet(
      tester,
      const RecommendationState(status: RecommendationStatus.success),
    );

    for (final String label in <String>['500 m', '1 km', '2 km', '5 km']) {
      expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
    }

    await tester.tap(find.widgetWithText(ChoiceChip, '1 km'));
    verify(() => cubit.setRadius(1000)).called(1);
  });

  testWidgets('bán kính đang chọn được đánh dấu', (tester) async {
    await pumpSheet(
      tester,
      const RecommendationState(
        status: RecommendationStatus.success,
        radiusM: 500,
      ),
    );

    ChoiceChip chip(String l) =>
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, l));
    expect(chip('500 m').selected, isTrue);
    expect(chip('2 km').selected, isFalse);
  });

  testWidgets('chạm thẻ: đóng sheet và báo vị trí địa điểm', (tester) async {
    LatLng? selected;
    await pumpSheet(
      tester,
      RecommendationState(
        status: RecommendationStatus.success,
        items: <Recommendation>[rec()],
      ),
      onSelect: (LatLng p) => selected = p,
    );

    await tester.tap(find.byKey(const ValueKey<String>('recommendation_n1')));
    await tester.pumpAndSettle();

    expect(selected, spot);
    expect(find.text('Gợi ý quanh đây'), findsNothing); 
  });

  testWidgets('nút bỏ qua gọi dismiss đúng id, không đóng sheet', (tester) async {
    await pumpSheet(
      tester,
      RecommendationState(
        status: RecommendationStatus.success,
        items: <Recommendation>[rec(id: 'x')],
      ),
    );

    await tester.tap(find.byTooltip('Bỏ qua gợi ý'));
    await tester.pump();

    verify(() => cubit.dismiss('x')).called(1);
    expect(find.text('Gợi ý quanh đây'), findsOneWidget);
  });

  testWidgets('bỏ qua lỗi: hiện thông báo', (tester) async {
    when(() => cubit.dismiss(any()))
        .thenAnswer((_) async => 'Không lưu được phản hồi');
    await pumpSheet(
      tester,
      RecommendationState(
        status: RecommendationStatus.success,
        items: <Recommendation>[rec()],
      ),
    );

    await tester.tap(find.byTooltip('Bỏ qua gợi ý'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Không lưu được phản hồi'), findsOneWidget);
  });

  testWidgets('chi tiết điểm: hiện bốn thành phần kèm trọng số', (tester) async {
    await pumpSheet(
      tester,
      RecommendationState(
        status: RecommendationStatus.success,
        items: <Recommendation>[rec()],
      ),
    );

    await tester.tap(find.byTooltip('Chi tiết điểm'));
    await tester.pumpAndSettle();

    expect(find.text('Khoảng cách'), findsOneWidget);
    expect(find.text('75% × 0,35'), findsOneWidget);
    expect(find.text('Sở thích danh mục'), findsOneWidget);
    expect(find.text('100% × 0,30'), findsOneWidget);
    expect(find.text('Tổng điểm'), findsOneWidget);
  });

  testWidgets('khởi đầu lạnh (wc = 0): thành phần sở thích ghi "chưa dùng"',
      (tester) async {
    await pumpSheet(
      tester,
      RecommendationState(
        status: RecommendationStatus.success,
        items: <Recommendation>[
          rec(weights: const ScoreWeights().withoutCategory()),
        ],
      ),
    );

    await tester.tap(find.byTooltip('Chi tiết điểm'));
    await tester.pumpAndSettle();

    expect(find.text('chưa dùng'), findsOneWidget);
  });
}