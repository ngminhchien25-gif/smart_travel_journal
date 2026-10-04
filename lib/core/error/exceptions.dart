class ServerException implements Exception {
  const ServerException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'ServerException($statusCode): $message';
}

class NetworkException implements Exception {
  const NetworkException([this.message = 'Không có kết nối mạng.']);

  final String message;

  @override
  String toString() => 'NetworkException: $message';
}

class UnauthorizedException implements Exception {
  const UnauthorizedException();

  @override
  String toString() => 'UnauthorizedException';
}

class CacheException implements Exception {
  const CacheException([this.message = 'Lỗi bộ nhớ cục bộ.']);

  final String message;

  @override
  String toString() => 'CacheException: $message';
}

class LocationPermissionException implements Exception {
  const LocationPermissionException({this.permanentlyDenied = false});

  final bool permanentlyDenied;

  @override
  String toString() =>
      'LocationPermissionException(permanentlyDenied: $permanentlyDenied)';
}

class LocationServiceDisabledException implements Exception {
  const LocationServiceDisabledException();

  @override
  String toString() => 'LocationServiceDisabledException';
}