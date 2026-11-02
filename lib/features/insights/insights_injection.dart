import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';
import 'package:dio/dio.dart';
import 'package:smart_travel_journal/features/insights/data/hive_trip_data_eraser.dart';

import 'domain/trip_data_eraser.dart';
import '../places/data/ai_config.dart';
import 'data/ai_trip_narrator_impl.dart';
import 'data/hive_trip_narrative_store.dart';
import 'domain/trip_narrative.dart';
import '../../core/utils/either_x.dart';
import '../notes/domain/entities/note.dart';
import '../notes/domain/repositories/note_repository.dart';
import '../places/domain/entities/place.dart';
import '../places/domain/repositories/place_repository.dart';
import 'data/export_directory.dart';
import 'data/hive_trip_archive.dart';
import 'data/hive_trip_correction_store.dart';
import 'domain/mode_classifier.dart';
import 'domain/stay_namer.dart';
import 'domain/trip_archive.dart';
import 'domain/trip_correction.dart';
import 'domain/trip_exporter.dart';
import 'presentation/cubit/trip_diary_cubit.dart';

Future<void> initInsights(GetIt sl) async {
  final Box<String> archiveBox = await Hive.openBox<String>(
    HiveTripArchive.boxName,
  );
  final Box<String> correctionBox = await Hive.openBox<String>(
    HiveTripCorrectionStore.boxName,
  );
  final Box<String> narrativeBox = await Hive.openBox<String>(
    HiveTripNarrativeStore.boxName,
  );

  sl
    ..registerLazySingleton<TripArchive>(() => HiveTripArchive(archiveBox))
    ..registerLazySingleton<TripCorrectionStore>(
      () => HiveTripCorrectionStore(correctionBox),
    )
    ..registerLazySingleton(
      () => TripExporter(
        getJourneys: sl(),
        archive: sl(),
        directory: defaultExportDirectory,
        corrections: sl<TripCorrectionStore>(),
      ),
    )
    ..registerLazySingleton(
      () => StayNamer(
        notes: () async => <NamedPlace>[
          for (final Note n
              in (await sl<NoteRepository>().getNotes()).rightOrNull ??
                  <Note>[])
            if (!n.isDeleted)
              NamedPlace(
                name: n.title,
                position: n.position,
                category: n.category,
                fromNote: true,
              ),
        ],
        osm: (LatLng center, double radiusM) async => <NamedPlace>[
          for (final PlaceDistance d
              in (await sl<PlaceRepository>().getPlacesNear(
                    center,
                    radiusM,
                  )).rightOrNull ??
                  <PlaceDistance>[])
            NamedPlace(
              name: d.place.name,
              position: d.place.position,
              category: d.place.category,
              fromNote: false,
            ),
        ],
      ),
    )
    ..registerLazySingleton<TripNarrativeStore>(
      () => HiveTripNarrativeStore(narrativeBox),
    )
    ..registerLazySingleton<TripNarrator>(
      () => AiTripNarratorImpl(sl<Dio>(), const AiConfig()),
    )
    ..registerLazySingleton<TripDataEraser>(
      () => HiveTripDataEraser(
        archive: archiveBox,
        corrections: correctionBox,
        narratives: narrativeBox,
      ),
    )
    ..registerFactory(
      () => TripDiaryCubit(
        archive: sl(),
        corrections: sl(),
        namer: sl(),
        classifier: ModeClassifier.bundled,
        narrator: sl(),
        narratives: sl(),
      ),
    );
  try {
    await purgeOrphanTripData(
      getJourneys: sl(),
      getActiveJourney: sl(),
      eraser: sl(),
    );
  } on Object {}
}
