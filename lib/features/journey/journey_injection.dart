import 'package:get_it/get_it.dart';

import '../insights/domain/fix_stats.dart';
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
import '../insights/domain/trip_archive.dart';
import 'domain/entities/track_point.dart';
import '../insights/domain/trip_data_eraser.dart';

Future<void> initJourney(GetIt sl) async {
  final boxes = await openJourneyBoxes();

  sl
    ..registerLazySingleton<JourneyLocalDataSource>(
      () => JourneyLocalDataSourceImpl(
        journeysBox: boxes.journeys,
        trackBox: boxes.track,
      ),
    )
    ..registerLazySingleton<JourneyRepository>(
      () => JourneyRepositoryImpl(sl()),
    )
    ..registerLazySingleton<LocationTracker>(GeolocatorLocationTracker.new)
    ..registerLazySingleton(() => StartJourney(sl()))
    ..registerLazySingleton(() => RecordTrackPoint(sl()))
    ..registerLazySingleton(
      () => FinishJourney(
        sl(),
        onRawTrack: (String id, List<TrackPoint> raw) =>
            sl<TripArchive>().saveRaw(id, raw),
      ),
    )
    ..registerLazySingleton(() => DiscardJourney(sl()))
    ..registerLazySingleton(() => GetActiveJourney(sl()))
    ..registerLazySingleton(() => GetActiveTrack(sl()))
    ..registerLazySingleton(() => GetJourneys(sl()))
    ..registerLazySingleton(
      () => DeleteJourney(
        sl(),
        onDeleted: (String id) => sl<TripDataEraser>().erase(id),
      ),
    )
    ..registerFactory(
      () => JourneysCubit(getJourneys: sl(), deleteJourney: sl()),
    )
    ..registerFactory(
      () => JourneyBloc(
        tracker: sl(),
        startJourney: sl(),
        recordTrackPoint: sl(),
        finishJourney: sl(),
        discardJourney: sl(),
        getActiveJourney: sl(),
        getActiveTrack: sl(),
        onModeLabel: (String id, int t, String m) =>
            sl<TripArchive>().addLabel(id, t, m),
        readModeLabel: (String id) async => sl<TripArchive>().currentLabel(id),
        onFixStats: (String id, FixStats s) => sl<FixStatsStore>().save(id, s),
      ),
    );
}
