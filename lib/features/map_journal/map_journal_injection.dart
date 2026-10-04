import 'package:get_it/get_it.dart';

import 'data/datasources/location_data_source.dart';
import 'data/repositories/location_repository_impl.dart';
import 'domain/repositories/location_repository.dart';
import 'domain/usecases/get_current_position.dart';
import 'domain/usecases/open_location_settings.dart';
import 'domain/usecases/watch_position.dart';
import 'presentation/cubit/location_cubit.dart';

void registerMapJournalDependencies(GetIt sl) {
  sl
    ..registerLazySingleton<LocationDataSource>(LocationDataSourceImpl.new)
    ..registerLazySingleton<LocationRepository>(
      () => LocationRepositoryImpl(sl<LocationDataSource>()),
    )
    ..registerLazySingleton<GetCurrentPosition>(
      () => GetCurrentPosition(sl<LocationRepository>()),
    )
    ..registerLazySingleton<WatchPosition>(
      () => WatchPosition(sl<LocationRepository>()),
    )
    ..registerLazySingleton<OpenLocationSettings>(
      () => OpenLocationSettings(sl<LocationRepository>()),
    )
    ..registerFactory<LocationCubit>(
      () => LocationCubit(
        getCurrentPosition: sl<GetCurrentPosition>(),
        watchPosition: sl<WatchPosition>(),
        openLocationSettings: sl<OpenLocationSettings>(),
      ),
    );
}