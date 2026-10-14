import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/usecases/get_ai_suggestions.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/ai_places_cubit.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/ai_places_state.dart';

class MockGetAiSuggestions extends Mock implements GetAiSuggestions {}

const LatLng origin = LatLng(10.7769, 106.7009);

AiSuggestion suggestion(String id) => AiSuggestion(
      place: Place(
        id: id,
        name: 'P$id',
        category: NoteCategory.cafe,
        position: origin,
        fetchedAt: DateTime.utc(2026, 10, 11),
      ),
      distanceM: 250,
      score: 0.8,
      reason: 'Gần bạn',
      generatedAt: DateTime.utc(2026, 10, 11),
    );

Either<Failure, List<AiSuggestion>> ok(List<String> ids) =>
    Right<Failure, List<AiSuggestion>>(ids.map(suggestion).toList());

void main() {
  late MockGetAiSuggestions get;

  setUpAll(() {
    registerFallbackValue(const GetAiSuggestionsParams(origin: origin));
  });

  setUp(() => get = MockGetAiSuggestions());

  AiPlacesCubit build() =>
      AiPlacesCubit(getAiSuggestions: get, origin: origin);

  GetAiSuggestionsParams lastParams() =>
      verify(() => get(captureAny())).captured.last as GetAiSuggestionsParams;

  test('trạng thái ban đầu: chờ, bán kính 1 km, không tự gọi AI', () {
    final AiPlacesCubit c = build();
    expect(c.state.status, AiPlacesStatus.idle);
    expect(c.state.radiusM, 1000);
    expect(AiPlacesCubit.radiusOptions, contains(1000));
    verifyNever(() => get(any()));
  });

  test('generate thành công: success kèm danh sách, gọi đúng gốc và bán kính', () async {
    when(() => get(any())).thenAnswer((_) async => ok(<String>['a', 'b']));
    final AiPlacesCubit c = build();

    await c.generate();

    expect(c.state.status, AiPlacesStatus.success);
    expect(c.state.items.map((AiSuggestion s) => s.place.id), <String>['a', 'b']);
    final GetAiSuggestionsParams p = lastParams();
    expect(p.origin, origin);
    expect(p.radiusM, 1000);
    expect(p.forceRefresh, isFalse);
    await c.close();
  });

  test('generate lỗi: failure kèm thông báo', () async {
    when(() => get(any())).thenAnswer((_) async =>
        const Left<Failure, List<AiSuggestion>>(
          ServerFailure('Dịch vụ AI tạm thời không khả dụng'),
        ));
    final AiPlacesCubit c = build();

    await c.generate();

    expect(c.state.status, AiPlacesStatus.failure);
    expect(c.state.errorMessage, 'Dịch vụ AI tạm thời không khả dụng');
    await c.close();
  });

  test('forceRefresh được chuyển xuống use case', () async {
    when(() => get(any())).thenAnswer((_) async => ok(<String>['a']));
    final AiPlacesCubit c = build();

    await c.generate(forceRefresh: true);

    expect(lastParams().forceRefresh, isTrue);
    await c.close();
  });

  test('bấm lần hai khi đang chờ: bỏ qua, chỉ gọi AI một lần', () async {
    final Completer<Either<Failure, List<AiSuggestion>>> pending =
        Completer<Either<Failure, List<AiSuggestion>>>();
    when(() => get(any())).thenAnswer((_) => pending.future);
    final AiPlacesCubit c = build();

    final Future<void> first = c.generate();
    expect(c.state.status, AiPlacesStatus.loading);
    await c.generate();

    pending.complete(ok(<String>['a']));
    await first;

    verify(() => get(any())).called(1);
    await c.close();
  });

  test('gọi lại sau khi lỗi: xóa thông báo lỗi cũ khi bắt đầu', () async {
    int calls = 0;
    when(() => get(any())).thenAnswer((_) async => ++calls == 1
        ? const Left<Failure, List<AiSuggestion>>(ServerFailure('lỗi'))
        : ok(<String>['a']));
    final AiPlacesCubit c = build();
    await c.generate();
    expect(c.state.errorMessage, 'lỗi');

    await c.generate();

    expect(c.state.status, AiPlacesStatus.success);
    expect(c.state.errorMessage, isNull);
    await c.close();
  });

  group('setRadius', () {
    test('về trạng thái chờ, xóa kết quả cũ và KHÔNG tự gọi AI', () async {
      when(() => get(any())).thenAnswer((_) async => ok(<String>['a']));
      final AiPlacesCubit c = build();
      await c.generate();
      clearInteractions(get);

      c.setRadius(2000);

      expect(c.state.radiusM, 2000);
      expect(c.state.status, AiPlacesStatus.idle);
      expect(c.state.items, isEmpty);
      verifyNever(() => get(any()));
      await c.close();
    });

    test('cùng bán kính: không đổi gì, giữ kết quả', () async {
      when(() => get(any())).thenAnswer((_) async => ok(<String>['a']));
      final AiPlacesCubit c = build();
      await c.generate();

      c.setRadius(1000);

      expect(c.state.status, AiPlacesStatus.success);
      expect(c.state.items, hasLength(1));
      await c.close();
    });

    test('lần gọi sau dùng bán kính mới', () async {
      when(() => get(any())).thenAnswer((_) async => ok(<String>['a']));
      final AiPlacesCubit c = build();

      c.setRadius(500);
      await c.generate();

      expect(lastParams().radiusM, 500);
      await c.close();
    });

    test('đổi bán kính khi đang chờ AI: bỏ kết quả của lần gọi cũ', () async {
      final Completer<Either<Failure, List<AiSuggestion>>> pending =
          Completer<Either<Failure, List<AiSuggestion>>>();
      when(() => get(any())).thenAnswer((_) => pending.future);
      final AiPlacesCubit c = build();

      final Future<void> inFlight = c.generate();
      c.setRadius(2000);
      pending.complete(ok(<String>['cu']));
      await inFlight;

      expect(c.state.status, AiPlacesStatus.idle);
      expect(c.state.items, isEmpty);
      expect(c.state.radiusM, 2000);
      await c.close();
    });
  });

  test('đóng cubit khi đang chờ AI: kết quả về muộn không gây lỗi', () async {
    final Completer<Either<Failure, List<AiSuggestion>>> pending =
        Completer<Either<Failure, List<AiSuggestion>>>();
    when(() => get(any())).thenAnswer((_) => pending.future);
    final AiPlacesCubit c = build();

    final Future<void> inFlight = c.generate();
    await c.close();
    pending.complete(ok(<String>['a']));

    await expectLater(inFlight, completes);
  });
}