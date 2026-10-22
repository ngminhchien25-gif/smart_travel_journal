import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/route_info.dart';
import '../../domain/repositories/directions_repository.dart';

const String _noRouteMessage = 'Không tìm thấy đường đi tới địa điểm này';

RouteInfo parseOsrmRoute(dynamic json) {
  final Object? routes = json is Map ? json['routes'] : null;
  if (routes is! List || routes.isEmpty || routes.first is! Map) {
    throw const FormatException('Phản hồi định tuyến thiếu "routes"');
  }
  final Map<dynamic, dynamic> r = routes.first as Map<dynamic, dynamic>;
  final Object? distance = r['distance'];
  final Object? duration = r['duration'];
  final Object? geometry = r['geometry'];
  final Object? coords = geometry is Map ? geometry['coordinates'] : null;
  if (distance is! num || duration is! num || coords is! List || coords.length < 2) {
    throw const FormatException('Tuyến đường không hợp lệ');
  }

  final List<LatLng> points = <LatLng>[];
  for (final Object? c in coords) {
    if (c is! List || c.length < 2 || c[0] is! num || c[1] is! num) {
      throw const FormatException('Tọa độ tuyến đường không hợp lệ');
    }
    points.add(LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()));
  }
  return RouteInfo(
    points: points,
    distanceM: distance.toDouble(),
    durationS: duration.toDouble(),
  );
}

bool _isNoRoute(dynamic body) =>
    body is Map && (body['code'] == 'NoRoute' || body['code'] == 'NoSegment');

class OsrmDirectionsRepository implements DirectionsRepository {
  OsrmDirectionsRepository(
    this._dio, {
    String baseUrl = 'https://routing.openstreetmap.de',
  }) : _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');

  final Dio _dio;
  final String _baseUrl;

  static String _prefix(TravelMode m) => switch (m) {
        TravelMode.walking => 'routed-foot',
        TravelMode.motorbike => 'routed-car',
        TravelMode.driving => 'routed-car',
      };

  static String _fmt(double v) => v.toStringAsFixed(6);

  @override
  Future<Either<Failure, RouteInfo>> getRoute({
    required LatLng from,
    required LatLng to,
    required TravelMode mode,
  }) async {
    final String coords = '${_fmt(from.longitude)},${_fmt(from.latitude)};'
        '${_fmt(to.longitude)},${_fmt(to.latitude)}';
    try {
      final Response<dynamic> res = await _dio.get<dynamic>(
        '$_baseUrl/${_prefix(mode)}/route/v1/driving/$coords',
        queryParameters: <String, String>{
          'overview': 'full',
          'geometries': 'geojson',
          'steps': 'false',
        },
      );
      final dynamic body = res.data is String ? jsonDecode(res.data as String) : res.data;
      if (_isNoRoute(body)) return const Left<Failure, RouteInfo>(ServerFailure(_noRouteMessage));

      final RouteInfo route = parseOsrmRoute(body);
      if (kDebugMode) {
        debugPrint('[route] ${mode.name}: ${route.distanceM.round()} m, '
            '${route.durationS.round()} s, ${route.points.length} điểm');
      }
      return Right<Failure, RouteInfo>(route);
    } on DioException catch (e) {
      if (kDebugMode) debugPrint('[route] lỗi ${e.type}: ${e.message}');
      return Left<Failure, RouteInfo>(_map(e));
    } on FormatException {
      return const Left<Failure, RouteInfo>(
        ServerFailure('Dữ liệu chỉ đường không hợp lệ'),
      );
    }
  }

  Failure _map(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return const NetworkFailure('Không kết nối được máy chủ chỉ đường');
      case DioExceptionType.badResponse:
        if (_isNoRoute(e.response?.data)) return const ServerFailure(_noRouteMessage);
        final int? code = e.response?.statusCode;
        if (code == 429 || code == 503 || code == 504) {
          return const ServerFailure('Máy chủ chỉ đường đang bận, thử lại sau');
        }
        return ServerFailure('Lỗi máy chủ chỉ đường ($code)');
      default:
        return const ServerFailure('Không tìm được đường đi');
    }
  }
}