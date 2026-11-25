import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:latlong2/latlong.dart';

import 'data/datasources/place_local_data_source.dart';
import 'data/hive_place_event_settings.dart';
import 'data/hive_place_event_store.dart';
import 'data/intent_search_service.dart';
import 'data/place_event_uploader.dart';
import 'data/place_photo_prefetcher.dart';
import 'data/place_photo_remote.dart';
import 'data/place_search_service.dart';
import 'data/search_intent_remote.dart';
import 'domain/entities/place.dart';
import 'domain/entities/place_photo.dart';
import 'domain/place_event_logger.dart';
import 'domain/repositories/place_repository.dart';
import 'domain/repositories/search_intent_source.dart';
import 'domain/repositories/place_event_store.dart';
import 'presentation/cubit/place_photos_cubit.dart';

/// Gọi sau initPlaces. Dùng chung Dio đã đăng nhập (sl<Dio>()) của ứng dụng.
Future<void> initPlaceEvents(GetIt sl) async {
  final Box<String> events = await Hive.openBox<String>('place_events');
  final Box<String> searches = await Hive.openBox<String>('place_searches');
  final Box<String> settingsBox = await Hive.openBox<String>(
    'place_event_settings',
  );

  sl
    ..registerLazySingleton<PlaceEventStore>(
      () => HivePlaceEventStore(events: events, searches: searches),
    )
    ..registerLazySingleton<PlaceEventSettings>(
      () => HivePlaceEventSettings(settingsBox),
    )
    ..registerLazySingleton<PlaceEventUploader>(
      () => PlaceEventUploader(dio: sl<Dio>(), store: sl<PlaceEventStore>()),
    )
    ..registerLazySingleton<PlaceEventLogger>(
      () => PlaceEventLogger(
        store: sl<PlaceEventStore>(),
        settings: sl<PlaceEventSettings>(),
        flush: () async {
          await sl<PlaceEventUploader>().flush();
        },
      ),
    )
    ..registerLazySingleton<PlaceSearchService>(
      () => PlaceSearchService(sl<PlaceLocalDataSource>()),
    )
    ..registerLazySingleton<SearchIntentSource>(
      () => SearchIntentRemote(sl<Dio>()),
    )
    ..registerLazySingleton<IntentSearchService>(
      () => IntentSearchService(
        source: sl<SearchIntentSource>(),
        places: () => sl<PlaceSearchService>().allPlaces,
      ),
    )
    ..registerLazySingleton<PlacePhotoRemote>(() => PlacePhotoRemote(sl<Dio>()))
    ..registerLazySingleton<PlacePhotoSource>(() => sl<PlacePhotoRemote>())
    ..registerLazySingleton<PlacePhotoCacheSource>(() => sl<PlacePhotoRemote>())
    ..registerLazySingleton<PlacePhotosCubit>(
      () => PlacePhotosCubit(
        source: sl<PlacePhotoSource>(),
        cacheSource: sl<PlacePhotoCacheSource>(),
      ),
      dispose: (PlacePhotosCubit c) => c.close(),
    )
    ..registerLazySingleton<PlacePhotoPrefetcher>(
      () => PlacePhotoPrefetcher(
        // Chỉ dùng địa điểm đã lưu trên máy (cacheOnly), không gọi Overpass.
        nearestPlaceIds: (LatLng center, int limit) async {
          final r = await sl<PlaceRepository>().getPlacesNear(
            center,
            _prefetchRadiusM,
            cacheOnly: true,
          );
          return r.fold((_) => <String>[], (List<PlaceDistance> near) {
            final List<PlaceDistance> sorted = List<PlaceDistance>.of(near)
              ..sort(
                (PlaceDistance a, PlaceDistance b) =>
                    a.distanceM.compareTo(b.distanceM),
              );
            return <String>[
              for (final PlaceDistance d in sorted.take(limit)) d.place.id,
            ];
          });
        },
        prefetch: (List<String> ids) => sl<PlacePhotosCubit>().prefetch(ids),
      ),
    );
}

/// Bán kính (m) quanh người dùng để chọn địa điểm tải trước ảnh.
const double _prefetchRadiusM = 1500;
