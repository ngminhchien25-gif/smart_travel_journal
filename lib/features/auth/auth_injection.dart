import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';

import 'data/datasources/auth_profile_store.dart';
import 'data/datasources/auth_remote_data_source.dart';
import 'data/repositories/auth_repository_impl.dart';
import 'domain/repositories/auth_repository.dart';
import 'domain/usecases/login.dart';
import 'domain/usecases/register.dart';
import 'domain/usecases/session_usecases.dart';
import 'presentation/cubit/auth_cubit.dart';

Future<void> initAuth(GetIt sl) async {
  final Box<String> profileBox = await Hive.openBox<String>('auth_profile');

  sl
    ..registerLazySingleton<AuthProfileStore>(() => HiveAuthProfileStore(profileBox))
    ..registerLazySingleton<AuthRemoteDataSource>(
      () => AuthRemoteDataSourceImpl(sl<Dio>()),
    )
    ..registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        remote: sl(),
        tokens: sl(),
        profile: sl(),
        localData: sl(),
      ),
    )
    ..registerLazySingleton(() => Login(sl()))
    ..registerLazySingleton(() => Register(sl()))
    ..registerLazySingleton(() => Logout(sl()))
    ..registerLazySingleton(() => GetCurrentUser(sl()))
    ..registerFactory(() => AuthCubit(
          login: sl(),
          register: sl(),
          logout: sl(),
          getCurrentUser: sl(),
          repository: sl(),
        ));
}