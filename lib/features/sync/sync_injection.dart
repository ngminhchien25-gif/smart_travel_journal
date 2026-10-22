import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import '../../core/utils/either_x.dart';
import '../auth/domain/usecases/session_usecases.dart';
import '../../core/network/connectivity_watcher.dart';
import '../auth/domain/local_user_data.dart';
import '../notes/data/datasources/note_local_data_source.dart';
import 'data/datasources/sync_meta_store.dart';
import 'data/datasources/sync_remote_data_source.dart';
import 'data/repositories/sync_local_impl.dart';
import 'data/sync_hive_setup.dart';
import 'data/sync_local_user_data.dart';
import 'domain/sync_ports.dart';
import 'domain/usecases/run_sync.dart';
import 'presentation/cubit/sync_cubit.dart';

Future<void> initSync(GetIt sl) async {
  final Box<String> metaBox = await openSyncMetaBox();

  sl
    ..registerLazySingleton<SyncMeta>(() => SyncMetaStore(metaBox))
    ..registerLazySingleton<SyncLocal>(
      () => SyncLocalImpl(sl<NoteLocalDataSource>()),
    )
    ..registerLazySingleton<SyncRemote>(() => SyncRemoteDataSource(sl<Dio>()))
    ..registerLazySingleton<LocalUserData>(
      () => SyncLocalUserData(sl<NoteLocalDataSource>(), sl<SyncMeta>()),
    )
    ..registerLazySingleton<ConnectivityWatcher>(
      () => ConnectivityPlusWatcher(sl<Connectivity>()),
    )
    ..registerLazySingleton(() => RunSync(sl(), sl(), sl()))
    ..registerFactory(() => SyncCubit(
          runSync: sl(),
          localData: sl(),
          meta: sl(),
          connectivity: sl(),
          hasSession: () async =>
              (await sl<GetCurrentUser>()(const NoAuthParams())).rightOrNull != null,
        ));
}