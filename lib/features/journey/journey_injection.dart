import 'package:get_it/get_it.dart';
import 'presentation/cubit/journeys_cubit.dart';
import 'data/datasources/journey_local_data_source.dart';
import 'data/journey_hive_setup.dart';
import 'data/repositories/journey_repository_impl.dart';
import 'data/services/geolocator_location_tracker.dart';
import 'domain/repositories/journey_repository.dart';
import 'domain/services/location_tracker.dart';
import 'domain/usecases/discard_journey.dart';
import 'domain/usecases/finish_journey.dart';
import 'domain/usecases/get_active_track.dart';
import 'domain/usecases/get_journeys.dart';
import 'domain/usecases/record_track_point.dart';
import 'domain/usecases/start_journey.dart';
import 'presentation/bloc/journey_bloc.dart';

Future<void> initJourney(GetIt sl) async {
  final boxes = await openJourneyBoxes();

  sl
    ..registerLazySingleton<JourneyLocalDataSource>(
      () => JourneyLocalDataSourceImpl(
        journeysBox: boxes.journeys,
        trackBox: boxes.track,
      ),
    )
    ..registerLazySingleton<JourneyRepository>(() => JourneyRepositoryImpl(sl()))
    ..registerLazySingleton<LocationTracker>(GeolocatorLocationTracker.new)
    ..registerLazySingleton(() => StartJourney(sl()))
    ..registerLazySingleton(() => RecordTrackPoint(sl()))
    ..registerLazySingleton(() => FinishJourney(sl()))
    ..registerLazySingleton(() => DiscardJourney(sl()))
    ..registerLazySingleton(() => GetActiveJourney(sl()))
    ..registerLazySingleton(() => GetActiveTrack(sl()))
    ..registerLazySingleton(() => GetJourneys(sl()))
    ..registerLazySingleton(() => DeleteJourney(sl()))
    ..registerFactory(() => JourneysCubit(getJourneys: sl(), deleteJourney: sl()))
    ..registerFactory(() => JourneyBloc(
          tracker: sl(),
          startJourney: sl(),
          recordTrackPoint: sl(),
          finishJourney: sl(),
          discardJourney: sl(),
          getActiveJourney: sl(),
          getActiveTrack: sl(),
        ));
}