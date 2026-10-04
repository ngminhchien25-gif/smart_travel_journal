import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../storage/token_storage.dart';
import 'api_config.dart';
import 'auth_interceptor.dart';

abstract final class DioClient {
  static Dio create({required TokenStorage tokenStorage}) {
    final BaseOptions options = BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout: ApiConfig.connectTimeout,
      sendTimeout: ApiConfig.sendTimeout,
      receiveTimeout: ApiConfig.receiveTimeout,
      contentType: Headers.jsonContentType,
      headers: <String, String>{'Accept': 'application/json'},
    );

    final Dio dio = Dio(options);
    final Dio bareDio = Dio(options); 

    dio.interceptors.add(
      AuthInterceptor(tokenStorage: tokenStorage, bareDio: bareDio),
    );

    if (kDebugMode) {
      dio.interceptors.add(
        LogInterceptor(
          requestHeader: false,
          requestBody: false,
          responseHeader: false,
          responseBody: false,
          logPrint: (Object o) => debugPrint('[Dio] $o'),
        ),
      );
    }

    return dio;
  }
}