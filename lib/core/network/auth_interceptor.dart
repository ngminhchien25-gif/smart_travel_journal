import 'package:dio/dio.dart';

import '../storage/token_storage.dart';
import 'api_config.dart';

class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({required this.tokenStorage, required this.bareDio});

  final TokenStorage tokenStorage;

  final Dio bareDio;

  static const String skipAuthKey = 'skipAuth';
  static const String _retriedKey = 'authRetried';

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[skipAuthKey] != true) {
      final String? token = await tokenStorage.readAccessToken();
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final RequestOptions request = err.requestOptions;
    final bool shouldTryRefresh = err.response?.statusCode == 401 &&
        request.extra[skipAuthKey] != true &&
        request.extra[_retriedKey] != true;

    if (!shouldTryRefresh) {
      handler.next(err);
      return;
    }

    try {
      final String? storedToken = await tokenStorage.readAccessToken();
      final String? sentToken = _bearerOf(request.headers['Authorization']);

      String? accessToken = storedToken;
      if (storedToken == null || storedToken == sentToken) {
        accessToken = await _refreshTokens();
      }

      if (accessToken == null) {
        handler.next(err); 
        return;
      }

      request.headers['Authorization'] = 'Bearer $accessToken';
      request.extra[_retriedKey] = true;
      handler.resolve(await bareDio.fetch<dynamic>(request));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<String?> _refreshTokens() async {
    final String? refreshToken = await tokenStorage.readRefreshToken();
    if (refreshToken == null) return null;

    try {
      final Response<dynamic> response = await bareDio.post<dynamic>(
        ApiConfig.refreshPath,
        data: <String, String>{'refresh_token': refreshToken},
        options: Options(extra: <String, dynamic>{skipAuthKey: true}),
      );

      final dynamic data = response.data;
      final dynamic newAccess = data is Map ? data['access_token'] : null;
      final dynamic newRefresh = data is Map ? data['refresh_token'] : null;
      if (newAccess is! String || newRefresh is! String) {
        await tokenStorage.clear();
        return null;
      }

      await tokenStorage.save(
        accessToken: newAccess,
        refreshToken: newRefresh,
      );
      return newAccess;
    } on DioException catch (e) {
      final int? status = e.response?.statusCode;
      if (status == 400 || status == 401 || status == 403) {
        await tokenStorage.clear();
        return null;
      }
      rethrow;
    }
  }

  static String? _bearerOf(Object? header) {
    if (header is! String) return null;
    const String prefix = 'Bearer ';
    return header.startsWith(prefix) ? header.substring(prefix.length) : null;
  }
}