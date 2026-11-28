import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../features/personalization/personalization_injection.dart';
import '../../features/places/events_injection.dart';
import '../../features/directions/directions_injection.dart';
import '../../features/auth/auth_injection.dart';
import '../../features/journey/journey_injection.dart';
import '../../features/map_journal/map_journal_injection.dart';
import '../../features/notes/notes_injection.dart';
import '../../features/places/places_injection.dart';
import '../../features/recommendation/recommendation_injection.dart';
import '../../features/sync/sync_injection.dart';
import '../network/dio_client.dart';
import '../network/network_info.dart';
import '../storage/hive_boxes.dart';
import '../storage/token_storage.dart';
import '../../features/insights/insights_injection.dart';
import '../storage/secure_key_value_store.dart';
import '../storage/secure_token_storage.dart';

final GetIt sl = GetIt.instance;

Future<void> configureDependencies() async {
  // ---- Storage ----
  final Box<String> authBox = await Hive.openBox<String>(HiveBoxes.auth);
  final SecureTokenStorage tokenStorage = SecureTokenStorage(
    const FlutterSecureKeyValueStore(),
  );
  try {
    await tokenStorage.migrateFrom(HiveTokenStorage(authBox));
  } on Object {}
  sl.registerLazySingleton<TokenStorage>(() => tokenStorage);

  // ---- Network ----
  sl.registerLazySingleton<Connectivity>(Connectivity.new);
  sl.registerLazySingleton<NetworkInfo>(
    () => NetworkInfoImpl(sl<Connectivity>()),
  );
  sl.registerLazySingleton<Dio>(
    () => DioClient.create(tokenStorage: sl<TokenStorage>()),
  );

  // ---- Features ----
  registerMapJournalDependencies(sl);
  await initNotes(sl);
  await initJourney(sl);
  await initInsights(sl);
  await initRecommendation(sl);
  await initPlaces(sl);
  await initPlaceEvents(sl);
  await initPersonalization(sl);
  await initSync(sl);
  await initAuth(sl);
  initDirections(sl);
}
