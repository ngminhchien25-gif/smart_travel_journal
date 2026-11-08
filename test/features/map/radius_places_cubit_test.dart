import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/radius_places_cubit.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/repositories/place_repository.dart';

const LatLng center = LatLng(10.85, 106.64);
const LatLng elsewhere = LatLng(10.86, 106.64);

PlaceDistance pd(String id) => PlaceDistance(
  place: Place(
    id: id,
    name: 'P$id',
    category: NoteCategory.cafe,
    position: center,
    fetchedAt: DateTime.utc(2026, 10, 30),
  ),
  distanceM: 10,
);

List<String> ids(RadiusPlacesState s) => <String>[
  for (final PlaceDistance p in s.places) p.place.id,
];

typedef Result = Either<Failure, List<PlaceDistance>>;

class FakePlaces extends Fake implements PlaceRepository {
  Result cached = const Right<Failure, List<PlaceDistance>>(<PlaceDistance>[]);
  Future<Result> Function(LatLng origin, double radiusM) fresh = (
    _,
    __,
  ) async => const Right<Failure, List<PlaceDistance>>(<PlaceDistance>[]);
  final List<({double radiusM, bool cacheOnly})> calls =
      <({double radiusM, bool cacheOnly})>[];

  @override
  Future<Result> getPlacesNear(
    LatLng origin,
    double radiusM, {
    bool forceRefresh = false,
    bool cacheOnly = false,
  }) async {
    calls.add((radiusM: radiusM, cacheOnly: cacheOnly));
    return cacheOnly ? cached : fresh(origin, radiusM);
  }
}

void main() {
  late FakePlaces repo;

  setUp(() => repo = FakePlaces());

  RadiusPlacesCubit build() =>
      RadiusPlacesCubit(repository: () => repo, debounce: Duration.zero);

  test('chưa gọi load: không đụng tới kho địa điểm', () {
    bool resolved = false;
    RadiusPlacesCubit(
      repository: () {
        resolved = true;
        return repo;
      },
    );

    expect(resolved, isFalse);
  });

  test(
    'hiện dữ liệu đã lưu ngay, rồi thay bằng dữ liệu mới khi tải xong',
    () async {
      final Completer<Result> net = Completer<Result>();
      repo.cached = Right<Failure, List<PlaceDistance>>(<PlaceDistance>[
        pd('a'),
      ]);
      repo.fresh = (_, __) => net.future;
      final RadiusPlacesCubit c = build();

      final Future<void> done = c.load(center);
      await pumpEventQueue();

      expect(c.state.status, RadiusPlacesStatus.loading);
      expect(ids(c.state), <String>['a']);

      net.complete(
        Right<Failure, List<PlaceDistance>>(<PlaceDistance>[pd('a'), pd('b')]),
      );
      await done;

      expect(c.state.status, RadiusPlacesStatus.ready);
      expect(ids(c.state), <String>['a', 'b']);
      expect(c.state.errorMessage, isNull);
      await c.close();
    },
  );

  test('luôn tải đúng một bán kính cố định; lần đầu chỉ đọc dữ liệu đã lưu, lần sau mới tải', () async {
    final RadiusPlacesCubit c = build();

    await c.load(center);

    expect(repo.calls.map((x) => x.cacheOnly).toList(), <bool>[true, false]);
    expect(
      repo.calls.every((x) => x.radiusM == RadiusPlacesCubit.fetchRadiusM),
      isTrue,
    );
    expect(RadiusPlacesCubit.fetchRadiusM, 2000);
    await c.close();
  });

  test('tải lỗi và không có dữ liệu nào: báo lỗi, danh sách rỗng', () async {
    repo.fresh = (_, __) async => const Left<Failure, List<PlaceDistance>>(
      NetworkFailure('Không kết nối được máy chủ'),
    );
    final RadiusPlacesCubit c = build();

    await c.load(center);

    expect(c.state.status, RadiusPlacesStatus.ready);
    expect(c.state.places, isEmpty);
    expect(c.state.errorMessage, 'Không kết nối được máy chủ');
    await c.close();
  });

  test('tải lại sau lỗi: lỗi được xóa khi có kết quả', () async {
    int n = 0;
    repo.fresh = (_, __) async => n++ == 0
        ? const Left<Failure, List<PlaceDistance>>(ServerFailure('bận'))
        : Right<Failure, List<PlaceDistance>>(<PlaceDistance>[pd('a')]);
    final RadiusPlacesCubit c = build();

    await c.load(center);
    expect(c.state.errorMessage, 'bận');
    await c.load(center);

    expect(c.state.errorMessage, isNull);
    expect(ids(c.state), <String>['a']);
    await c.close();
  });

  test('yêu cầu cũ chạy chậm không ghi đè kết quả của yêu cầu mới', () async {
    final Completer<Result> slow = Completer<Result>();
    repo.fresh = (LatLng origin, _) => origin == center
        ? slow.future
        : Future<Result>.value(
            Right<Failure, List<PlaceDistance>>(<PlaceDistance>[pd('b')]),
          );
    final RadiusPlacesCubit c = build();

    final Future<void> first = c.load(center);
    await pumpEventQueue();
    await c.load(elsewhere);
    slow.complete(
      Right<Failure, List<PlaceDistance>>(<PlaceDistance>[pd('a')]),
    );
    await first;

    expect(ids(c.state), <String>['b']);
    await c.close();
  });

  test('clear: về trạng thái chờ và bỏ yêu cầu đang chạy', () async {
    final Completer<Result> net = Completer<Result>();
    repo.fresh = (_, __) => net.future;
    final RadiusPlacesCubit c = build();

    final Future<void> pending = c.load(center);
    await pumpEventQueue();
    c.clear();
    net.complete(Right<Failure, List<PlaceDistance>>(<PlaceDistance>[pd('a')]));
    await pending;

    expect(c.state, const RadiusPlacesState());
    await c.close();
  });

  test('đóng cubit giữa chừng: không ném lỗi', () async {
    final Completer<Result> net = Completer<Result>();
    repo.fresh = (_, __) => net.future;
    final RadiusPlacesCubit c = build();

    final Future<void> pending = c.load(center);
    await pumpEventQueue();
    await c.close();
    net.complete(Right<Failure, List<PlaceDistance>>(<PlaceDistance>[pd('a')]));

    await pending;
  });
}
