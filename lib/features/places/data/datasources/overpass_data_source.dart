import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../../../notes/domain/entities/note_category.dart';
import '../models/place_model.dart';

abstract class PlaceRemoteDataSource {
  Future<Either<Failure, List<PlaceModel>>> fetchNearby({
    required LatLng center,
    required double radiusM,
  });
}

const Set<String> _foodAmenities = <String>{
  'restaurant',
  'fast_food',
  'bar',
  'pub',
  'food_court',
  'ice_cream',
};
const Set<String> _lodgingTourism = <String>{
  'hotel',
  'hostel',
  'guest_house',
  'apartment',
};
const Set<String> _sightTourism = <String>{
  'attraction',
  'museum',
  'gallery',
  'viewpoint',
  'zoo',
  'theme_park',
};
const Set<String> _shops = <String>{
  'mall',
  'supermarket',
  'convenience',
  'department_store',
  'clothes',
  'books',
};

NoteCategory? categoryFromTags(Map<String, dynamic> tags) {
  final Object? amenity = tags['amenity'];
  final Object? tourism = tags['tourism'];
  final Object? shop = tags['shop'];

  if (amenity == 'cafe') return NoteCategory.cafe;
  if (_foodAmenities.contains(amenity)) return NoteCategory.food;
  if (_lodgingTourism.contains(tourism)) return NoteCategory.lodging;
  if (_sightTourism.contains(tourism)) return NoteCategory.sightseeing;
  if (_shops.contains(shop)) return NoteCategory.shopping;
  return null;
}

const int overpassMaxElements = 150;

String buildOverpassQuery({required LatLng center, required double radiusM}) {
  final String around =
      'around:${radiusM.round()},'
      '${center.latitude.toStringAsFixed(5)},'
      '${center.longitude.toStringAsFixed(5)}';
  return '[out:json][timeout:20];\n'
      '(\n'
      '  nwr["amenity"~"^(restaurant|cafe|fast_food|bar|pub|food_court|ice_cream)\$"]["name"]($around);\n'
      '  nwr["tourism"~"^(attraction|museum|gallery|viewpoint|zoo|theme_park|hotel|hostel|guest_house|apartment)\$"]["name"]($around);\n'
      '  nwr["shop"~"^(mall|supermarket|convenience|department_store|clothes|books)\$"]["name"]($around);\n'
      ');\n'
      'out center $overpassMaxElements;';
}

String? overpassRuntimeError(dynamic json) {
  if (json is! Map) return null;
  final Object? remark = json['remark'];
  if (remark is String && remark.toLowerCase().contains('runtime error')) {
    return remark;
  }
  return null;
}

List<PlaceModel> parseOverpass(dynamic json, int fetchedAtMs) {
  final Object? elements = json is Map ? json['elements'] : null;
  if (elements is! List) {
    throw const FormatException('Phản hồi Overpass thiếu "elements"');
  }

  final Set<String> seen = <String>{};
  final List<PlaceModel> out = <PlaceModel>[];
  for (final Object? e in elements) {
    if (e is! Map) continue;
    final Object? tagsRaw = e['tags'];
    if (tagsRaw is! Map) continue;
    final Map<String, dynamic> tags = Map<String, dynamic>.from(tagsRaw);

    final Object? rawName = tags['name:vi'] ?? tags['name'];
    final String name = rawName is String ? rawName.trim() : '';
    if (name.isEmpty) continue;

    final NoteCategory? category = categoryFromTags(tags);
    if (category == null) continue;

    final Object? center = e['center'];
    final Object? lat = e['lat'] ?? (center is Map ? center['lat'] : null);
    final Object? lon = e['lon'] ?? (center is Map ? center['lon'] : null);
    if (lat is! num || lon is! num) continue;

    final String id = '${e['type']}/${e['id']}';
    if (!seen.add(id)) continue;

    out.add(
      PlaceModel(
        id: id,
        name: name.length > 120 ? name.substring(0, 120) : name,
        categoryId: category.id,
        latitude: lat.toDouble(),
        longitude: lon.toDouble(),
        fetchedAtMs: fetchedAtMs,
      ),
    );
  }
  return out;
}

class OverpassDataSource implements PlaceRemoteDataSource {
  OverpassDataSource(
    this._dio, {
    this.fallbackEndpoints = const <String>[],
    this.retryPrimaryOnce = false,
    this.retryDelay = Duration.zero,
    this.attemptTimeout,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Dio _dio;
  final DateTime Function() _clock;

  /// Địa chỉ đầy đủ của các máy chủ Overpass dự phòng, thử lần lượt khi máy chủ chính
  /// quá tải. Mặc định rỗng (không thử lại), nên hành vi cũ không đổi.
  final List<String> fallbackEndpoints;

  /// Thử lại máy chủ chính một lần nữa trước khi sang máy chủ dự phòng.
  final bool retryPrimaryOnce;

  /// Chờ trước mỗi lần thử lại, để không dồn dập vào máy chủ đang quá tải.
  final Duration retryDelay;

  /// Thời gian chờ phản hồi cho MỖI lần thử (null: dùng mặc định của Dio).
  final Duration? attemptTimeout;

  @override
  Future<Either<Failure, List<PlaceModel>>> fetchNearby({
    required LatLng center,
    required double radiusM,
  }) async {
    final String query = buildOverpassQuery(center: center, radiusM: radiusM);
    // '' = baseUrl của Dio; địa chỉ đầy đủ sẽ ghi đè baseUrl.
    final List<String> urls = <String>[
      '',
      if (retryPrimaryOnce) '',
      ...fallbackEndpoints,
    ];

    late Either<Failure, List<PlaceModel>> last;
    for (int i = 0; i < urls.length; i++) {
      if (i > 0 && retryDelay > Duration.zero) {
        await Future<void>.delayed(retryDelay);
      }
      final ({Either<Failure, List<PlaceModel>> result, bool retryable}) a =
          await _attempt(urls[i], query, radiusM);
      last = a.result;
      // Thành công, hoặc lỗi mà thử máy chủ khác cũng không giúp gì: dừng.
      if (a.result.isRight() || !a.retryable) return a.result;
      if (kDebugMode && i < urls.length - 1) {
        debugPrint('[places] thử lại lần ${i + 2}/${urls.length}');
      }
    }
    return last;
  }

  Future<({Either<Failure, List<PlaceModel>> result, bool retryable})> _attempt(
    String url,
    String query,
    double radiusM,
  ) async {
    try {
      final Response<dynamic> res = await _dio.post<dynamic>(
        url,
        data: <String, String>{'data': query},
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          receiveTimeout: attemptTimeout,
        ),
      );
      final dynamic body = res.data is String
          ? jsonDecode(res.data as String)
          : res.data;

      final String? runtimeError = overpassRuntimeError(body);
      if (runtimeError != null) {
        if (kDebugMode) {
          debugPrint('[places] Overpass báo lỗi truy vấn: $runtimeError');
        }
        return (
          result: const Left<Failure, List<PlaceModel>>(
            ServerFailure('Máy chủ dữ liệu địa điểm đang quá tải, thử lại sau'),
          ),
          retryable: true,
        );
      }

      final List<PlaceModel> places = parseOverpass(
        body,
        _clock().toUtc().millisecondsSinceEpoch,
      );
      if (kDebugMode) {
        debugPrint(
          '[places] Overpass trả ${places.length} địa điểm '
          '(bán kính ${radiusM.round()} m)',
        );
      }
      return (
        result: Right<Failure, List<PlaceModel>>(places),
        retryable: false,
      );
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[places] Overpass lỗi ${e.type}: ${e.message} | ${e.error}',
        );
      }
      return (
        result: Left<Failure, List<PlaceModel>>(_map(e)),
        retryable: _isTransient(e),
      );
    } on FormatException {
      return (
        result: const Left<Failure, List<PlaceModel>>(
          ServerFailure('Dữ liệu địa điểm không hợp lệ'),
        ),
        retryable: false,
      );
    }
  }

  /// Lỗi tạm thời (mạng, quá tải) mới đáng thử lại; 4xx khác thì thử lại cũng vô ích.
  bool _isTransient(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return true;
      case DioExceptionType.badResponse:
        const Set<int> transient = <int>{429, 500, 502, 503, 504};
        return transient.contains(e.response?.statusCode);
      default:
        return false;
    }
  }

  Failure _map(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return const NetworkFailure(
          'Không kết nối được máy chủ dữ liệu địa điểm',
        );
      case DioExceptionType.badResponse:
        final int? code = e.response?.statusCode;
        if (code == 429 || code == 502 || code == 503 || code == 504) {
          return const ServerFailure(
            'Máy chủ dữ liệu địa điểm đang bận, thử lại sau',
          );
        }
        return ServerFailure('Lỗi máy chủ dữ liệu địa điểm ($code)');
      default:
        return const ServerFailure('Không tải được dữ liệu địa điểm');
    }
  }
}
