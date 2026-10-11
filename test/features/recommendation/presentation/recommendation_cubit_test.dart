import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/recommendation.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/recommendation_reason.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/score_weights.dart';
import 'package:smart_travel_journal/features/recommendation/domain/usecases/dismiss_recommendation.dart';
import 'package:smart_travel_journal/features/recommendation/domain/usecases/get_recommendations.dart';
import 'package:smart_travel_journal/features/recommendation/presentation/cubit/recommendation_cubit.dart';
import 'package:smart_travel_journal/features/recommendation/presentation/cubit/recommendation_state.dart';

class MockGetRecommendations extends Mock implements GetRecommendations {}
class MockDismissRecommendation extends Mock implements DismissRecommendation {}

const LatLng origin = LatLng(10.7769, 106.7009);

Recommendation rec(String id) {
  final DateTime t = DateTime.utc(2026, 10, 5);
  return Recommendation(
    note: Note(
      id: id,
      title: 'N$id',
      category: NoteCategory.cafe,
      position: origin,
      createdAt: t,
      updatedAt: t,
    ),
    score: 0.8,
    distanceM: 250,
    breakdown: const ScoreBreakdown(
      distance: 0.75,
      category: 1,
      rating: 0.5,
      time: 1,
      weights: ScoreWeights(),
    ),
    reasons: const <RecommendationReason>[NearbyReason(250)],
  );
}

Either<Failure, List<Recommendation>> ok(List<String> ids) =>
    Right<Failure, List<Recommendation>>(ids.map(rec).toList());

List<String> ids(RecommendationCubit c) =>
    c.state.items.map((Recommendation r) => r.note.id).toList();

void main() {
  late MockGetRecommendations get;
  late MockDismissRecommendation dismiss;

  setUpAll(() {
    registerFallbackValue(const GetRecommendationsParams(origin: origin));
  });

  setUp(() {
    get = MockGetRecommendations();
    dismiss = MockDismissRecommendation();
  });

  RecommendationCubit build() => RecommendationCubit(
        getRecommendations: get,
        dismissRecommendation: dismiss,
      );

  GetRecommendationsParams lastParams() =>
      verify(() => get(captureAny())).captured.last as GetRecommendationsParams;

  test('trạng thái ban đầu: đang tải, bán kính 2 km', () {
    final RecommendationCubit c = build();
    expect(c.state.status, RecommendationStatus.loading);
    expect(c.state.radiusM, 2000);
  });

  test('load thành công: success kèm danh sách, gọi với đúng gốc và bán kính', () async {
    when(() => get(any())).thenAnswer((_) async => ok(<String>['a', 'b']));
    final RecommendationCubit c = build();

    await c.load(origin);

    expect(c.state.status, RecommendationStatus.success);
    expect(ids(c), <String>['a', 'b']);
    final GetRecommendationsParams p = lastParams();
    expect(p.origin, origin);
    expect(p.radiusM, 2000);
    await c.close();
  });

  test('load lỗi: failure kèm thông báo', () async {
    when(() => get(any())).thenAnswer((_) async =>
        const Left<Failure, List<Recommendation>>(CacheFailure('hỏng')));
    final RecommendationCubit c = build();

    await c.load(origin);

    expect(c.state.status, RecommendationStatus.failure);
    expect(c.state.errorMessage, 'hỏng');
    await c.close();
  });

  test('setRadius nạp lại với bán kính mới; cùng bán kính thì không gọi lại', () async {
    when(() => get(any())).thenAnswer((_) async => ok(<String>['a']));
    final RecommendationCubit c = build();
    await c.load(origin);

    await c.setRadius(1000);
    expect(c.state.radiusM, 1000);
    expect(lastParams().radiusM, 1000);

    clearInteractions(get);
    await c.setRadius(1000);
    verifyNever(() => get(any()));
    await c.close();
  });

  test('setRadius trước khi có gốc: chỉ đổi bán kính, không truy vấn', () async {
    final RecommendationCubit c = build();
    await c.setRadius(500);
    expect(c.state.radiusM, 500);
    verifyNever(() => get(any()));
    await c.close();
  });

  test('kết quả của truy vấn cũ bị bỏ khi đã đổi bán kính', () async {
    final Completer<Either<Failure, List<Recommendation>>> slow =
        Completer<Either<Failure, List<Recommendation>>>();
    final Completer<Either<Failure, List<Recommendation>>> fast =
        Completer<Either<Failure, List<Recommendation>>>();
    when(() => get(any())).thenAnswer((Invocation inv) {
      final GetRecommendationsParams p =
          inv.positionalArguments.first as GetRecommendationsParams;
      return p.radiusM == 2000 ? slow.future : fast.future;
    });
    final RecommendationCubit c = build();

    final Future<void> first = c.load(origin); 
    final Future<void> second = c.setRadius(1000); 
    fast.complete(ok(<String>['moi']));
    await second;
    slow.complete(ok(<String>['cu'])); // về muộn
    await first;

    expect(ids(c), <String>['moi']);
    expect(c.state.radiusM, 1000);
    await c.close();
  });

  test('dismiss thành công: trả null, gỡ ngay và nạp lại để lấp chỗ trống', () async {
    int calls = 0;
    when(() => get(any())).thenAnswer((_) async =>
        ++calls == 1 ? ok(<String>['a', 'b']) : ok(<String>['b', 'c']));
    when(() => dismiss(any()))
        .thenAnswer((_) async => const Right<Failure, Unit>(unit));
    final RecommendationCubit c = build();
    await c.load(origin);

    expect(await c.dismiss('a'), isNull);

    verify(() => dismiss('a')).called(1);
    expect(ids(c), <String>['b', 'c']);
    await c.close();
  });

  test('dismiss lỗi: trả thông báo, giữ nguyên danh sách, không nạp lại', () async {
    when(() => get(any())).thenAnswer((_) async => ok(<String>['a', 'b']));
    when(() => dismiss(any())).thenAnswer((_) async =>
        const Left<Failure, Unit>(CacheFailure('Không lưu được phản hồi')));
    final RecommendationCubit c = build();
    await c.load(origin);
    clearInteractions(get);

    expect(await c.dismiss('a'), 'Không lưu được phản hồi');

    expect(ids(c), <String>['a', 'b']);
    verifyNever(() => get(any()));
    await c.close();
  });

  test('nạp lại âm thầm sau dismiss thất bại: giữ danh sách, không báo lỗi', () async {
    int calls = 0;
    when(() => get(any())).thenAnswer((_) async => ++calls == 1
        ? ok(<String>['a', 'b'])
        : const Left<Failure, List<Recommendation>>(CacheFailure('hỏng')));
    when(() => dismiss(any()))
        .thenAnswer((_) async => const Right<Failure, Unit>(unit));
    final RecommendationCubit c = build();
    await c.load(origin);

    expect(await c.dismiss('a'), isNull);

    expect(c.state.status, RecommendationStatus.success);
    expect(ids(c), <String>['b']);
    await c.close();
  });

  test('retry nạp lại bằng cùng gốc và bán kính', () async {
    int calls = 0;
    when(() => get(any())).thenAnswer((_) async => ++calls == 1
        ? const Left<Failure, List<Recommendation>>(CacheFailure('hỏng'))
        : ok(<String>['a']));
    final RecommendationCubit c = build();
    await c.load(origin);
    expect(c.state.status, RecommendationStatus.failure);

    await c.retry();

    expect(c.state.status, RecommendationStatus.success);
    expect(ids(c), <String>['a']);
    await c.close();
  });
}