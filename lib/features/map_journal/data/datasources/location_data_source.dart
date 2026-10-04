import 'package:geolocator/geolocator.dart'
    hide LocationServiceDisabledException;
import '../../../../core/error/exceptions.dart';
import '../models/geo_position_model.dart';

abstract interface class LocationDataSource {
  Future<GeoPositionModel> getCurrentPosition();
  Stream<GeoPositionModel> watchPosition();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

class LocationDataSourceImpl implements LocationDataSource {
  const LocationDataSourceImpl();

  static const LocationSettings _streamSettings = LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 5,
  );

  Future<void> _ensureReady() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationServiceDisabledException();
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    switch (permission) {
      case LocationPermission.denied:
      case LocationPermission.unableToDetermine:
        throw const LocationPermissionException();
      case LocationPermission.deniedForever:
        throw const LocationPermissionException(permanentlyDenied: true);
      case LocationPermission.whileInUse:
      case LocationPermission.always:
        return;
    }
  }

  @override
  Future<GeoPositionModel> getCurrentPosition() async {
    await _ensureReady();
    final Position position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    return GeoPositionModel.fromGeolocator(position);
  }

  @override
  Stream<GeoPositionModel> watchPosition() async* {
    await _ensureReady();
    yield* Geolocator.getPositionStream(locationSettings: _streamSettings)
        .map(GeoPositionModel.fromGeolocator);
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}