import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/di/injection_container.dart';
import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/places/data/place_photo_prefetcher.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_photo.dart';
import 'package:smart_travel_journal/features/places/domain/place_event_logger.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/place_photos_cubit.dart';
import 'package:smart_travel_journal/features/places/presentation/place_tracking.dart';

import '../../helpers/place_event_test_data.dart';

class ThrowingStore extends MemoryEventStore {
  @override
  Future<void> addEvent(PlaceEvent event) async => throw StateError('hỏng');
}

class RecordingSource implements PlacePhotoSource {
  final List<List<String>> calls = <List<String>>[];

  @override
  Future<Either<Failure, PlacePhotosResult>> fetch(List<String> ids) async {
    calls.add(ids);
    return const Right<Failure, PlacePhotosResult>(
      PlacePhotosResult(photos: <String, PlacePhoto?>{}),
    );
  }
}

PlaceEventLogger logger(MemoryEventStore store) => PlaceEventLogger(
  store: store,
  settings: FakeSettings(),
  flush: () async {},
  flushDelay: const Duration(minutes: 5),
);

void main() {
  setUp(() async => sl.reset());
  tearDown(() async => sl.reset());

  test('chưa đăng ký dịch vụ nào: không làm gì và không ném lỗi', () {
    expect(() {
      trackPlace('node/1', PlaceEventType.open);
      trackSearch(query: 'nhà thờ', resultCount: 1);
      requestPlacePhotos(<String>['node/1']);
      prefetchNearbyPlacePhotos(const LatLng(10.78, 106.70));
    }, returnsNormally);
  });

  test('đã đăng ký bộ ghi: sự kiện và câu tìm vào hàng đợi', () async {
    final MemoryEventStore store = MemoryEventStore();
    final PlaceEventLogger l = logger(store);
    sl.registerSingleton<PlaceEventLogger>(l);

    trackPlace('node/1', PlaceEventType.open);
    trackSearch(query: 'nhà thờ', resultCount: 2);
    await pumpEventQueue();

    expect(store.events.single.placeId, 'node/1');
    expect(store.searches.single.query, 'nhà thờ');
    l.dispose();
  });

  test('trackSearch kèm ý định của AI', () async {
    final MemoryEventStore store = MemoryEventStore();
    final PlaceEventLogger l = logger(store);
    sl.registerSingleton<PlaceEventLogger>(l);

    trackSearch(
      query: 'địa điểm hẹn hò',
      resultCount: 5,
      intent: const <String, Object?>{
        'categories': <String>['ca_phe'],
        'summary': 'Quán yên tĩnh',
      },
    );
    await pumpEventQueue();

    expect(store.searches.single.intent?['summary'], 'Quán yên tĩnh');
    expect(store.searches.single.resultCount, 5);
    l.dispose();
  });

  test('bộ ghi bị lỗi khi ghi: lỗi bị nuốt, không làm hỏng giao diện', () async {
    final PlaceEventLogger l = logger(ThrowingStore());
    sl.registerSingleton<PlaceEventLogger>(l);

    trackPlace('node/1', PlaceEventType.save);
    await pumpEventQueue(); // nếu lỗi không bị nuốt thì test sẽ thất bại ở đây

    l.dispose();
  });

  test('đã đăng ký bộ nhớ ảnh: xin ảnh được chuyển cho nó', () async {
    final RecordingSource source = RecordingSource();
    final PlacePhotosCubit cubit = PlacePhotosCubit(
      source: source,
      retryDelay: Duration.zero,
    );
    sl.registerSingleton<PlacePhotosCubit>(cubit);

    requestPlacePhotos(<String>['a', 'b']);
    await pumpEventQueue();

    expect(source.calls.single, <String>['a', 'b']);
    await cubit.close();
  });

  test('withPlacePhotos: không đăng ký thì trả nguyên widget, có đăng ký thì bọc provider', () async {
    const SizedBox child = SizedBox();
    expect(withPlacePhotos(child), same(child));

    final PlacePhotosCubit cubit = PlacePhotosCubit(source: RecordingSource());
    sl.registerSingleton<PlacePhotosCubit>(cubit);

    expect(withPlacePhotos(child), isA<BlocProvider<PlacePhotosCubit>>());
    await cubit.close();
  });

  test('prefetchNearbyPlacePhotos: đã đăng ký bộ tải trước thì vị trí được chuyển cho nó', () async {
    final List<LatLng> seen = <LatLng>[];
    sl.registerSingleton<PlacePhotoPrefetcher>(
      PlacePhotoPrefetcher(
        nearestPlaceIds: (LatLng c, int limit) async {
          seen.add(c);
          return <String>['node/1'];
        },
        prefetch: (List<String> ids) async {},
      ),
    );

    prefetchNearbyPlacePhotos(const LatLng(10.78, 106.70));
    await pumpEventQueue();

    expect(seen, <LatLng>[const LatLng(10.78, 106.70)]);
  });

  test('prefetchNearbyPlacePhotos: bộ tải trước hỏng thì không ném lỗi ra ngoài', () async {
    sl.registerSingleton<PlacePhotoPrefetcher>(
      PlacePhotoPrefetcher(
        nearestPlaceIds: (LatLng c, int limit) async =>
            throw StateError('hỏng'),
        prefetch: (List<String> ids) async {},
      ),
    );

    prefetchNearbyPlacePhotos(const LatLng(10.78, 106.70));
    await pumpEventQueue(); // nếu lỗi không bị nuốt thì test sẽ thất bại ở đây
  });
}
