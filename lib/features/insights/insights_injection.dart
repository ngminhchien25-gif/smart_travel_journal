import 'dart:async';

import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import '../../core/utils/either_x.dart';
import '../notes/domain/entities/note.dart';
import '../notes/domain/repositories/note_repository.dart';
import '../places/data/ai_config.dart';
import '../places/domain/entities/place.dart';
import '../personalization/domain/visit_recorder.dart';
import '../places/domain/repositories/place_repository.dart';
import 'data/ai_trip_narrator_impl.dart';
import 'data/export_directory.dart';
import 'data/hive_fix_stats_store.dart';
import 'data/hive_trip_archive.dart';
import 'data/hive_trip_correction_store.dart';
import 'data/hive_trip_data_eraser.dart';
import 'data/hive_trip_narrative_store.dart';
import 'domain/fix_stats.dart';
import 'domain/mode_classifier.dart';
import 'domain/stay_namer.dart';
import 'domain/trip_archive.dart';
import 'domain/trip_correction.dart';
import 'domain/trip_data_eraser.dart';
import 'domain/trip_exporter.dart';
import 'domain/trip_narrative.dart';
import 'presentation/cubit/trip_diary_cubit.dart';
import 'presentation/cubit/weekly_summary_cubit.dart';

/// Điểm dừng đã gắn một địa điểm OSM thành lượt "ghé" cho cá nhân hóa. Dịch vụ có thể chưa đăng ký (test, hoặc
/// initPersonalization chưa chạy): khi đó bỏ qua. Không bao giờ ném lỗi.
void _reportStay(String placeId, DateTime startedAt, Duration stayed) {
  try {
    final GetIt locator = GetIt.instance;
    if (!locator.isRegistered<VisitRecorder>()) return;
    unawaited(
      locator<VisitRecorder>()
          .recordStay(placeId: placeId, startedAt: startedAt, stayed: stayed)
          .catchError((Object _) => false),
    );
  } on Object {
    // bỏ qua
  }
}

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

  Future<List<NamedPlace>> notePlaces() async => <NamedPlace>[
    for (final Note n
        in (await sl<NoteRepository>().getNotes()).rightOrNull ?? <Note>[])
      if (!n.isDeleted)
        NamedPlace(
          name: n.title,
          position: n.position,
          category: n.category,
          fromNote: true,
        ),
  ];

  Future<List<NamedPlace>> osmPlaces(
    LatLng center,
    double radiusM, {
    required bool cacheOnly,
  }) async => <NamedPlace>[
    for (final PlaceDistance d
        in (await sl<PlaceRepository>().getPlacesNear(
              center,
              radiusM,
              cacheOnly: cacheOnly,
            )).rightOrNull ??
            <PlaceDistance>[])
      NamedPlace(
        id: d.place.id,
        name: d.place.name,
        position: d.place.position,
        category: d.place.category,
        fromNote: false,
      ),
  ];

  sl
    ..registerLazySingleton<TripArchive>(() => HiveTripArchive(archiveBox))
    ..registerLazySingleton<FixStatsStore>(() => HiveFixStatsStore(archiveBox))
    ..registerLazySingleton<TripCorrectionStore>(
      () => HiveTripCorrectionStore(correctionBox),
    )
    ..registerLazySingleton<TripNarrativeStore>(
      () => HiveTripNarrativeStore(narrativeBox),
    )
    ..registerLazySingleton(
      () => TripExporter(
        getJourneys: sl(),
        archive: sl(),
        directory: defaultExportDirectory,
        corrections: sl<TripCorrectionStore>(),
        fixStats: sl<FixStatsStore>(),
      ),
    )
    ..registerLazySingleton(
      () => StayNamer(
        notes: notePlaces,
        osm: (LatLng c, double r) => osmPlaces(c, r, cacheOnly: false),
      ),
    )
    ..registerLazySingleton<StayNamer>(
      () => StayNamer(
        notes: notePlaces,
        osm: (LatLng c, double r) => osmPlaces(c, r, cacheOnly: true),
      ),
      instanceName: 'cache',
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
        onStayAtPlace: _reportStay,
        narratives: sl(),
      ),
    )
    ..registerFactory(
      () => WeeklySummaryCubit(
        getJourneys: sl(),
        archive: sl(),
        corrections: sl(),
        classifier: ModeClassifier.bundled,
        nameOf: (LatLng p) => sl<StayNamer>(instanceName: 'cache').resolve(p),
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
