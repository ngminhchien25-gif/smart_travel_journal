import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';

/// Ảnh của một địa điểm (Wikimedia Commons), luôn kèm giấy phép và tác giả để ghi công.
class PlacePhoto extends Equatable {
  const PlacePhoto({
    required this.thumbUrl,
    required this.pageUrl,
    required this.license,
    required this.author,
    required this.attribution,
  });

  final String thumbUrl;
  final String pageUrl;
  final String license;
  final String author;

  /// Dòng ghi công sẵn dùng, ví dụ "Ảnh: Nguyễn A · CC BY-SA 4.0 · Wikimedia Commons".
  final String attribution;

  /// Chỉ nhận đường dẫn ảnh https; trả null nếu thiếu trường hoặc không hợp lệ.
  static PlacePhoto? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final Object? thumb = json['thumb_url'];
    final Object? page = json['page_url'];
    final Object? license = json['license'];
    final Object? author = json['author'];
    final Object? attribution = json['attribution'];
    if (thumb is! String || !thumb.startsWith('https://')) return null;
    return PlacePhoto(
      thumbUrl: thumb,
      pageUrl: page is String ? page : '',
      license: license is String ? license : '',
      author: author is String ? author : '',
      attribution: attribution is String ? attribution : '',
    );
  }

  @override
  List<Object?> get props => <Object?>[
    thumbUrl,
    pageUrl,
    license,
    author,
    attribution,
  ];
}

class PlacePhotosResult extends Equatable {
  const PlacePhotosResult({
    required this.photos,
    this.pending = const <String>[],
    this.enabled = true,
  });

  /// Khóa có mặt nghĩa là đã biết kết quả; giá trị null nghĩa là không có ảnh.
  final Map<String, PlacePhoto?> photos;

  /// Đang được máy chủ tìm ở nền: hỏi lại sau vài giây.
  final List<String> pending;

  /// False khi máy chủ chưa cấu hình tìm ảnh: ngừng hỏi.
  final bool enabled;

  @override
  List<Object?> get props => <Object?>[photos, pending, enabled];
}

abstract interface class PlacePhotoSource {
  Future<Either<Failure, PlacePhotosResult>> fetch(List<String> ids);
}

/// Chỉ lấy những ảnh máy chủ đã có sẵn (đã nạp trước hoặc đã tìm trước đó), không kích hoạt việc tìm ảnh.
/// Khóa vắng mặt trong kết quả nghĩa là máy chủ chưa kiểm tra địa điểm đó.
abstract interface class PlacePhotoCacheSource {
  Future<Either<Failure, PlacePhotosResult>> fetchCached(List<String> ids);
}
