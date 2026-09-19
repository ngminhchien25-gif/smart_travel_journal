// lib/main.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app/app.dart';
import 'core/di/injection_container.dart';
import 'core/observers/app_bloc_observer.dart';
import 'core/services/background_tracking_service.dart';

/// Điểm vào của ứng dụng "Nhật ký hành trình tích hợp gợi ý địa điểm thông minh".
///
/// Thứ tự khởi tạo (quan trọng, không đổi thứ tự tùy tiện):
/// 1. Flutter binding      -> cần cho mọi plugin native.
/// 2. Error handlers       -> bắt lỗi sớm nhất có thể, kể cả lỗi lúc khởi tạo.
/// 3. Hive                 -> lớp cache offline-first, phải sẵn sàng trước DI
///                            vì DI sẽ mở các box và đăng ký adapter.
/// 4. Dependency Injection -> đăng ký DataSource, Repository, UseCase, Bloc.
/// 5. Background service   -> cấu hình isolate ghi route liên tục (GPS logging).
/// 6. runApp
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  _configureErrorHandlers();

  // Khóa hướng dọc: bản đồ + timeline được thiết kế cho portrait.
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  // Hive lưu tại thư mục documents của app (không bị hệ thống dọn như cache).
  await Hive.initFlutter();

  // Đăng ký adapter, mở box, dựng Dio/Interceptors, repository, bloc factory.
  await configureDependencies();

  // Chỉ cấu hình service (chưa start). Việc start/stop do JourneyBloc điều khiển
  // khi người dùng bấm "Bắt đầu hành trình".
  await BackgroundTrackingService.initialize();

  Bloc.observer = AppBlocObserver();

  runApp(const SmartTravelJournalApp());
}

/// Gom toàn bộ lỗi chưa được xử lý về một điểm.
/// - [FlutterError.onError]: lỗi trong framework (build/layout/paint).
/// - [PlatformDispatcher.onError]: lỗi async không có try/catch (thay cho
///   runZonedGuarded, không cần bọc zone và tránh lỗi "zone mismatch").
void _configureErrorHandlers() {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    _reportError(details.exception, details.stack);
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    _reportError(error, stack);
    // true = đã xử lý, không làm crash app.
    return true;
  };
}

void _reportError(Object error, StackTrace? stack) {
  if (kDebugMode) {
    debugPrint('[UnhandledError] $error');
    debugPrintStack(stackTrace: stack);
  }
  // Điểm gắn Crashlytics/Sentry khi tích hợp giám sát production.
}