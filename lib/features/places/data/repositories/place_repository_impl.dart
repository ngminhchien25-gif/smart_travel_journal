import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/geo/geo_utils.dart';
import '../../../../core/utils/either_x.dart';
import '../../domain/entities/place.dart';
import '../../domain/repositories/place_repository.dart';
import '../datasources/overpass_data_source.dart';
import '../datasources/place_local_data_source.dart';
import '../models/place_model.dart';
import '../place_seed_loader.dart' show SeedCoverage;

class PlaceRepositoryImpl implements PlaceRepository {
  PlaceRepositoryImpl(
    this._remote,
    this._local, {
    DateTime Function()? clock,
    SeedCoverage? Function()? coverage,
  }) : _clock = clock ?? DateTime.now,
       _coverage = coverage;

  static const Duration areaTtl = Duration(hours: 24);

  static const double fetchMarginM = 100;

  final PlaceRemoteDataSource _remote;
  final PlaceLocalDataSource _local;
  final DateTime Function() _clock;

  final SeedCoverage? Function()? _coverage;

  static LatLng roundedOrigin(LatLng o) => LatLng(
    double.parse(o.latitude.toStringAsFixed(3)),
    double.parse(o.longitude.toStringAsFixed(3)),
  );

  static String areaKeyFor(LatLng center, double radiusM) =>
      '${center.latitude.toStringAsFixed(3)}_'
      '${center.longitude.toStringAsFixed(3)}_${radiusM.round()}';

  @override
  Future<Either<Failure, List<PlaceDistance>>> getPlacesNear(
    LatLng origin,
    double radiusM, {
    bool forceRefresh = false,
    bool cacheOnly = false,
  }) async {
    try {
      final LatLng center = roundedOrigin(origin);
      final String areaKey = areaKeyFor(center, radiusM);
      final int nowMs = _clock().toUtc().millisecondsSinceEpoch;
      final int? fetchedAt = _local.areaFetchedAtMs(areaKey);
      final bool fresh =
          fetchedAt != null && nowMs - fetchedAt < areaTtl.inMilliseconds;
      final bool seeded = _coverage?.call()?.covers(origin, radiusM) ?? false;

      Failure? remoteFailure;
      String source = seeded
          ? 'dữ liệu tải sẵn trên máy'
          : (cacheOnly || (fresh && !forceRefresh)
                ? 'dùng dữ liệu đã lưu'
                : 'vừa tải');
      if (!cacheOnly && !seeded && (forceRefresh || !fresh)) {
        final Either<Failure, List<PlaceModel>> r = await _remote.fetchNearby(
          center: center,
          radiusM: radiusM + fetchMarginM,
        );
        final List<PlaceModel>? fetched = r.rightOrNull;
        if (fetched == null) {
          remoteFailure = r.leftOrNull;
          source = 'tải lỗi, dùng dữ liệu cũ';
          if (kDebugMode)
            debugPrint('[places] tải lỗi: ${remoteFailure?.message}');
        } else {
          await _local.upsertAll(fetched);
          if (fetched.isNotEmpty) {
            await _local.markAreaFetched(areaKey, nowMs);
          }
        }
      }

      final List<({PlaceModel item, double distanceM})> nearby =
          withinRadius<PlaceModel>(
            _local.all(),
            (PlaceModel m) => LatLng(m.latitude, m.longitude),
            origin,
            radiusM,
          );
      if (kDebugMode) {
        debugPrint(
          '[places] trả ${nearby.length} địa điểm trong ${radiusM.round()} m '
          '(vùng $areaKey, $source)',
        );
      }

      if (nearby.isEmpty && remoteFailure != null) {
        return Left<Failure, List<PlaceDistance>>(remoteFailure);
      }
      return Right<Failure, List<PlaceDistance>>(<PlaceDistance>[
        for (final ({PlaceModel item, double distanceM}) r in nearby)
          PlaceDistance(place: r.item.toEntity(), distanceM: r.distanceM),
      ]);
    } on HiveError catch (e) {
      return Left<Failure, List<PlaceDistance>>(
        CacheFailure('Không đọc được địa điểm đã lưu: ${e.message}'),
      );
    }
  }
}
