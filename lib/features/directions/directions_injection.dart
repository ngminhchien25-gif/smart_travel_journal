import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import 'data/geolocator_origin_provider.dart';
import 'data/repositories/osrm_directions_repository.dart';
import 'domain/repositories/directions_repository.dart';
import 'domain/repositories/origin_provider.dart';
import 'domain/usecases/get_route.dart';
import 'presentation/cubit/directions_cubit.dart';

const String _routingBase = String.fromEnvironment(
  'ROUTING_BASE_URL',
  defaultValue: 'https://routing.openstreetmap.de',
);

void initDirections(GetIt sl) {
  sl
    ..registerLazySingleton<Dio>(
      () => Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        headers: <String, String>{
          'User-Agent': 'Diago/1.0 (vn.edu.hcmunre.smart_travel_journal)',
        },
      )),
      instanceName: 'routing',
    )
    ..registerLazySingleton<DirectionsRepository>(
      () => OsrmDirectionsRepository(
        sl<Dio>(instanceName: 'routing'),
        baseUrl: _routingBase,
      ),
    )
    ..registerLazySingleton<OriginProvider>(GeolocatorOriginProvider.new)
    ..registerLazySingleton(() => GetRoute(sl()))
    ..registerFactory(() => DirectionsCubit(getRoute: sl(), origin: sl()));
}