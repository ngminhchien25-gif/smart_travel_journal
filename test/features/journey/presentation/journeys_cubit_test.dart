import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/get_journeys.dart';
import 'package:smart_travel_journal/features/journey/presentation/cubit/journeys_cubit.dart';
import 'package:smart_travel_journal/features/journey/presentation/cubit/journeys_state.dart';

class MockGetJourneys extends Mock implements GetJourneys {}
class MockDeleteJourney extends Mock implements DeleteJourney {}

Journey j(String id) => Journey(
      id: id,
      name: 'H$id',
      startedAt: DateTime.utc(2026, 10, 5),
      endedAt: DateTime.utc(2026, 10, 5, 1),
    );

void main() {
  late MockGetJourneys get;
  late MockDeleteJourney delete;

  setUpAll(() => registerFallbackValue(const NoJourneyParams()));

  setUp(() {
    get = MockGetJourneys();
    delete = MockDeleteJourney();
  });

  JourneysCubit build() => JourneysCubit(getJourneys: get, deleteJourney: delete);

  test('trạng thái ban đầu là đang tải', () {
    expect(build().state.status, JourneysStatus.loading);
  });

  test('load thành công: success kèm danh sách', () async {
    when(() => get(any())).thenAnswer(
        (_) async => Right<Failure, List<Journey>>(<Journey>[j('1'), j('2')]));
    final JourneysCubit c = build();

    await c.load();

    expect(c.state.status, JourneysStatus.success);
    expect(c.state.journeys.map((Journey x) => x.id), <String>['1', '2']);
    await c.close();
  });

  test('load lỗi: failure kèm thông báo', () async {
    when(() => get(any())).thenAnswer((_) async =>
        const Left<Failure, List<Journey>>(CacheFailure('hỏng')));
    final JourneysCubit c = build();

    await c.load();

    expect(c.state.status, JourneysStatus.failure);
    expect(c.state.errorMessage, 'hỏng');
    await c.close();
  });

  test('delete thành công: trả null và gỡ khỏi danh sách', () async {
    when(() => get(any())).thenAnswer(
        (_) async => Right<Failure, List<Journey>>(<Journey>[j('1'), j('2')]));
    when(() => delete(any()))
        .thenAnswer((_) async => const Right<Failure, Unit>(unit));
    final JourneysCubit c = build();
    await c.load();

    expect(await c.delete('1'), isNull);
    expect(c.state.journeys.map((Journey x) => x.id), <String>['2']);
    await c.close();
  });

  test('delete lỗi: trả thông báo và giữ nguyên danh sách', () async {
    when(() => get(any())).thenAnswer(
        (_) async => Right<Failure, List<Journey>>(<Journey>[j('1')]));
    when(() => delete(any())).thenAnswer((_) async =>
        const Left<Failure, Unit>(CacheFailure('Không xóa được hành trình')));
    final JourneysCubit c = build();
    await c.load();

    expect(await c.delete('1'), 'Không xóa được hành trình');
    expect(c.state.journeys, hasLength(1));
    await c.close();
  });
}