import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'data/datasources/place_local_data_source.dart';
import 'data/hive_place_event_settings.dart';
import 'data/hive_place_event_store.dart';
import 'data/place_event_uploader.dart';
import 'data/place_photo_remote.dart';
import 'data/place_search_service.dart';
import 'domain/entities/place_photo.dart';
import 'domain/place_event_logger.dart';
import 'domain/repositories/place_event_store.dart';
import 'presentation/cubit/place_photos_cubit.dart';

/// Gọi sau initPlaces. Dùng chung Dio đã đăng nhập (sl<Dio>()) của ứng dụng.
Future<void> initPlaceEvents(GetIt sl) async {
  final Box<String> events = await Hive.openBox<String>('place_events');
  final Box<String> searches = await Hive.openBox<String>('place_searches');
  final Box<String> settingsBox = await Hive.openBox<String>('place_event_settings');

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
    ..registerLazySingleton<PlacePhotoSource>(() => PlacePhotoRemote(sl<Dio>()))
    ..registerLazySingleton<PlacePhotosCubit>(
      () => PlacePhotosCubit(source: sl<PlacePhotoSource>()),
      dispose: (PlacePhotosCubit c) => c.close(),
    );
}
