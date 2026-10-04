import 'package:equatable/equatable.dart';

sealed class Failure extends Equatable {
  const Failure(this.message);

  final String message;

  @override
  List<Object?> get props => <Object?>[message];
}

final class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'Không có kết nối mạng.']);
}

final class ServerFailure extends Failure {
  const ServerFailure(super.message, {this.statusCode});

  final int? statusCode;

  @override
  List<Object?> get props => <Object?>[message, statusCode];
}

final class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure([
    super.message = 'Phiên đăng nhập đã hết hạn.',
  ]);
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

final class CacheFailure extends Failure {
  const CacheFailure([super.message = 'Không thể đọc/ghi dữ liệu cục bộ.']);
}

final class LocationPermissionFailure extends Failure {
  const LocationPermissionFailure({
    this.permanentlyDenied = false,
    String message = 'Ứng dụng chưa được cấp quyền truy cập vị trí.',
  }) : super(message);

  final bool permanentlyDenied;

  @override
  List<Object?> get props => <Object?>[message, permanentlyDenied];
}

final class LocationServiceDisabledFailure extends Failure {
  const LocationServiceDisabledFailure([
    super.message = 'Dịch vụ định vị (GPS) đang tắt.',
  ]);
}

final class UnexpectedFailure extends Failure {
  const UnexpectedFailure([super.message = 'Đã xảy ra lỗi không xác định.']);
}