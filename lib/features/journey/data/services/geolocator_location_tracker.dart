import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_android/geolocator_android.dart';
import 'package:geolocator_apple/geolocator_apple.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../domain/entities/track_point.dart';
import '../../domain/services/location_tracker.dart';
import 'resilient_stream.dart';
import 'screen_awake.dart';
import 'tracking_prefs.dart';

class GeolocatorLocationTracker implements LocationTracker {
  GeolocatorLocationTracker({TrackingPrefs? prefs, ScreenAwake? screenAwake})
      : _prefsOverride = prefs,
        _awake = screenAwake ?? const WakelockScreenAwake();

  static const int distanceFilterM = 10;

  final TrackingPrefs? _prefsOverride;
  final ScreenAwake _awake;
  Future<TrackingPrefs>? _prefsFuture;

  Future<TrackingPrefs> _prefs() =>
      _prefsFuture ??= _prefsOverride != null ? Future<TrackingPrefs>.value(_prefsOverride) : HiveTrackingPrefs.open();

  @override
  Future<void> prepare() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final PermissionStatus s = await Permission.notification.status;
      if (s.isDenied) await Permission.notification.request();
    } catch (_) {
      // bỏ qua: thông báo chỉ là phần phụ
    }
    await _requestBatteryExemption();
  }

  /// Xin miễn tối ưu pin một lần: nhiều máy (nhất là Xiaomi) đóng băng ứng dụng khi tắt màn hình lâu.
  Future<void> _requestBatteryExemption() async {
    try {
      final TrackingPrefs prefs = await _prefs();
      if (prefs.askedBatteryOptimization) return;
      final PermissionStatus s = await Permission.ignoreBatteryOptimizations.status;
      await prefs.markAskedBatteryOptimization();
      if (s.isGranted) return;
      await Permission.ignoreBatteryOptimizations.request();
    } catch (_) {
      // bỏ qua: không xin được thì vẫn ghi hành trình như cũ
    }
  }

  LocationSettings _settings({bool forceLocationManager = false}) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterM,
          intervalDuration: const Duration(seconds: 5),
          // Máy không có hoặc trục trặc dịch vụ Google: dùng bộ định vị gốc của Android.
          forceLocationManager: forceLocationManager,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Diago đang ghi hành trình',
            notificationText: 'Nhấn để mở ứng dụng',
            notificationChannelName: 'Ghi hành trình',
            enableWakeLock: true,
            setOngoing: true,
          ),
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return AppleSettings(
          accuracy: LocationAccuracy.high,
          activityType: ActivityType.fitness,
          distanceFilter: distanceFilterM,
          pauseLocationUpdatesAutomatically: false,
          showBackgroundLocationIndicator: true,
          allowBackgroundLocationUpdates: true,
        );
      default:
        return const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterM,
        );
    }
  }

  Future<void> _keepAwakeIfWanted() async {
    try {
      if ((await _prefs()).keepScreenOn) await _awake.enable();
    } catch (_) {
      // bỏ qua: giữ sáng màn hình chỉ là phần phụ
    }
  }

  Future<void> _releaseAwake() async {
    try {
      await _awake.disable();
    } catch (_) {
      // bỏ qua
    }
  }

  @override
  Stream<TrackPoint> positions() {
    // Dùng StreamController (không dùng async*) để hủy đăng ký có hiệu lực ngay, kể cả khi đang đứng yên và
    // chưa có điểm mới: màn hình hết bị giữ sáng và luồng vị trí được đóng ngay khi dừng ghi hành trình.
    late final StreamController<TrackPoint> controller;
    StreamSubscription<Position>? subscription;
    Future<void> awake = Future<void>.value();

    controller = StreamController<TrackPoint>(
      onListen: () {
        awake = _keepAwakeIfWanted();
        // Luồng vị trí lỗi hoặc bị đóng bất ngờ thì mở lại (tối đa 5 lần liên tiếp); từ lần thử thứ 3 chuyển sang
        // bộ định vị gốc. Hết quyền hoặc tắt dịch vụ vị trí thì dừng ngay và báo người dùng.
        subscription = resilientStream<Position>(
          open: (int failures) => Geolocator.getPositionStream(
            locationSettings: _settings(forceLocationManager: failures >= 2),
          ),
          isFatal: (Object e) => e is PermissionDeniedException || e is LocationServiceDisabledException,
        ).listen(
          (Position p) => controller.add(
            TrackPoint(
              position: LatLng(p.latitude, p.longitude),
              accuracyM: p.accuracy,
              timestamp: p.timestamp.toUtc(),
            ),
          ),
          onError: (Object e, StackTrace st) {
            if (e is PermissionDeniedException) {
              controller.addError(const LocationTrackingException('Chưa được cấp quyền vị trí'), st);
            } else if (e is LocationServiceDisabledException) {
              controller.addError(const LocationTrackingException('Dịch vụ vị trí đang tắt'), st);
            } else {
              controller.addError(e, st);
            }
            unawaited(controller.close());
          },
          onDone: () => unawaited(controller.close()),
          cancelOnError: true,
        );
      },
      onCancel: () async {
        await subscription?.cancel();
        subscription = null;
        await awake; // chờ bật xong rồi mới tắt, tránh tắt trước khi kịp bật
        await _releaseAwake();
      },
    );
    return controller.stream;
  }
}
