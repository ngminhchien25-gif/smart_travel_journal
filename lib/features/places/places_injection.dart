import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:get_it/get_it.dart';
import 'package:latlong2/latlong.dart';

import '../notes/domain/entities/note.dart';
import '../personalization/domain/profile_service.dart';
import 'data/ai_config.dart';
import 'data/datasources/overpass_data_source.dart';
import 'data/datasources/place_local_data_source.dart';
import 'data/place_seed_loader.dart';
import 'data/places_hive_setup.dart';
import 'data/repositories/ai_recommender_impl.dart';
import 'data/repositories/ai_suggestion_cache_impl.dart';
import 'data/repositories/place_repository_impl.dart';
import 'domain/repositories/ai_recommender.dart';
import 'domain/repositories/ai_suggestion_cache.dart';
import 'domain/repositories/place_repository.dart';
import 'domain/usecases/get_ai_suggestions.dart';
import 'presentation/cubit/ai_places_cubit.dart';

const String _overpassFallbackRaw = String.fromEnvironment(
  'OVERPASS_FALLBACK_URLS',
);

List<String> _parseUrls(String raw) => raw
    .split(',')
    .map((String s) => s.trim())
    .where((String s) => s.isNotEmpty)
    .toList();

Future<void> initPlaces(GetIt sl) async {
  final boxes = await openPlacesBoxes();
  const AiConfig aiConfig = AiConfig();
  final PlaceSeedMeta seedMeta = HiveSeedMeta(boxes.areas);

  sl
    ..registerLazySingleton<Dio>(
      () => Dio(
        BaseOptions(
          baseUrl: 'https://overpass-api.de/api/interpreter',
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 30),
          headers: <String, String>{
            'User-Agent': 'Diago/1.0 (vn.edu.hcmunre.smart_travel_journal)',
          },
        ),
      ),
      instanceName: 'overpass',
    )
    ..registerLazySingleton<Dio>(
      () => Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 45),
        ),
      ),
      instanceName: 'ai',
    )
    ..registerLazySingleton<PlaceRemoteDataSource>(
      () => OverpassDataSource(
        sl<Dio>(instanceName: 'overpass'),
        fallbackEndpoints: _parseUrls(_overpassFallbackRaw),
        retryPrimaryOnce: true,
        retryDelay: const Duration(milliseconds: 1500),
        attemptTimeout: const Duration(seconds: 25),
      ),
    )
    ..registerLazySingleton<PlaceLocalDataSource>(
      () => PlaceLocalDataSourceImpl(
        placesBox: boxes.places,
        areasBox: boxes.areas,
      ),
    )
    ..registerLazySingleton<PlaceSeedMeta>(() => seedMeta)
    ..registerLazySingleton(
      () => PlaceSeedLoader(
        loadAsset: rootBundle.loadString,
        local: sl<PlaceLocalDataSource>(),
        meta: seedMeta,
      ),
    )
    ..registerLazySingleton<PlaceRepository>(
      () =>
          PlaceRepositoryImpl(sl(), sl(), coverage: () => seedMeta.coverage()),
    )
    ..registerLazySingleton<AiRecommender>(
      () => AiRecommenderImpl(sl<Dio>(), aiConfig),
    )
    ..registerLazySingleton<AiSuggestionCache>(
      () => AiSuggestionCacheImpl(boxes.ai),
    )
    ..registerLazySingleton(
      () => GetAiSuggestions(
        sl(),
        sl(),
        sl(),
        sl(),
        // Hồ sơ sở thích dựng trên máy (ghi chú + lịch sử). Chỉ mức ưa thích theo nhóm được gửi cho AI.
        // Dịch vụ cá nhân hóa chưa đăng ký thì trả null: gợi ý chạy như cũ.
        preferences: (List<Note> notes) => sl.isRegistered<ProfileService>()
            ? sl<ProfileService>().build(notes)
            : null,
      ),
    )
    ..registerFactoryParam<AiPlacesCubit, LatLng, void>(
      (LatLng origin, _) => AiPlacesCubit(
        getAiSuggestions: sl(),
        origin: origin,
        autoExpand: true,
      ),
    );

  unawaited(sl<PlaceSeedLoader>().ensureSeeded());
}
