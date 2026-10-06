import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_android/geolocator_android.dart';
import 'package:geolocator_apple/geolocator_apple.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../domain/entities/track_point.dart';
import '../../domain/services/location_tracker.dart';

class GeolocatorLocationTracker implements LocationTracker {
  static const int distanceFilterM = 10;

  @override
  Future<void> prepare() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final PermissionStatus s = await Permission.notification.status;
      if (s.isDenied) await Permission.notification.request();
    } catch (_) {
    }
  }

  LocationSettings _settings() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterM,
          intervalDuration: const Duration(seconds: 5),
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

  @override
  Stream<TrackPoint> positions() async* {
    try {
      await for (final Position p
          in Geolocator.getPositionStream(locationSettings: _settings())) {
        yield TrackPoint(
          position: LatLng(p.latitude, p.longitude),
          accuracyM: p.accuracy,
          timestamp: p.timestamp.toUtc(),
        );
      }
    } on PermissionDeniedException {
      throw const LocationTrackingException('Chưa được cấp quyền vị trí');
    } on LocationServiceDisabledException {
      throw const LocationTrackingException('Dịch vụ vị trí đang tắt');
    }
  }
}