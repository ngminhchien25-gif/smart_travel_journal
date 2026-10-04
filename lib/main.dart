import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app/app.dart';
import 'core/di/injection_container.dart';
import 'core/observers/app_bloc_observer.dart';
import 'core/services/background_tracking_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  _configureErrorHandlers();

  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  await Hive.initFlutter();

  await configureDependencies();

  await BackgroundTrackingService.initialize();

  Bloc.observer = AppBlocObserver();

  runApp(const SmartTravelJournalApp());
}
void _configureErrorHandlers() {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    _reportError(details.exception, details.stack);
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    _reportError(error, stack);
    return true;
  };
}

void _reportError(Object error, StackTrace? stack) {
  if (kDebugMode) {
    debugPrint('[UnhandledError] $error');
    debugPrintStack(stackTrace: stack);
  }
}