import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';

abstract final class BackgroundTrackingService {
  static const String positionEvent = 'position';
  static const String stopEvent = 'stop';

  static final FlutterBackgroundService _service = FlutterBackgroundService();

  static Future<void> initialize() async {
    await _service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: false,
        isForegroundMode: true,
        foregroundServiceTypes: <AndroidForegroundType>[
          AndroidForegroundType.location,
        ],
        initialNotificationTitle: 'Nhật ký hành trình',
        initialNotificationContent: 'Đang ghi lại hành trình của bạn',
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: onStart,
        onBackground: onIosBackground,
      ),
    );
  }

  static Future<bool> start() => _service.startService();

  static void stop() => _service.invoke(stopEvent);

  static Future<bool> get isRunning => _service.isRunning();

  static Stream<Map<String, dynamic>?> get positions =>
      _service.on(positionEvent);
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  return true;
}

@pragma('vm:entry-point')
Future<void> onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  StreamSubscription<Position>? subscription;

  service.on(BackgroundTrackingService.stopEvent).listen((_) async {
    await subscription?.cancel();
    await service.stopSelf();
  });

  subscription = Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    ),
  ).listen(
    (Position p) {
      service.invoke(BackgroundTrackingService.positionEvent, <String, dynamic>{
        'lat': p.latitude,
        'lng': p.longitude,
        'accuracy': p.accuracy,
        'ts': p.timestamp.millisecondsSinceEpoch,
      });
    },
    onError: (Object _) async {
      await subscription?.cancel();
      await service.stopSelf();
    },
  );
}