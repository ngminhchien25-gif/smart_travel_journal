import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/di/injection_container.dart';
import '../data/place_photo_prefetcher.dart';
import '../domain/entities/place_event.dart';
import '../domain/place_event_logger.dart';
import 'cubit/place_photos_cubit.dart';

// Các hàm dưới đây là cầu nối từ giao diện tới bộ ghi sự kiện và bộ nhớ ảnh. Chúng KHÔNG BAO GIỜ ném lỗi và không
// làm gì nếu dịch vụ chưa được đăng ký (ví dụ trong test giao diện): theo dõi chỉ là phần phụ, không được làm hỏng
// màn hình.

/// Ghi một tín hiệu của người dùng quanh địa điểm (xem, mở, lưu, chỉ đường...).
void trackPlace(String placeId, PlaceEventType type) {
  try {
    if (!sl.isRegistered<PlaceEventLogger>()) return;
    unawaited(
      sl<PlaceEventLogger>().log(placeId, type).catchError((Object _) {}),
    );
  } on Object {
    // bỏ qua
  }
}

/// Ghi một lần tìm kiếm đã ổn định (người dùng ngừng gõ hoặc đã bấm vào kết quả). [intent] có khi tìm bằng AI.
void trackSearch({
  required String query,
  required int resultCount,
  Map<String, Object?>? intent,
}) {
  try {
    if (!sl.isRegistered<PlaceEventLogger>()) return;
    unawaited(
      sl<PlaceEventLogger>()
          .logSearch(query: query, resultCount: resultCount, intent: intent)
          .catchError((Object _) {}),
    );
  } on Object {
    // bỏ qua
  }
}

/// Xin ảnh cho các địa điểm (máy chủ tìm ở nền, kết quả hiện dần trong PlacePhotoView).
void requestPlacePhotos(Iterable<String> ids) {
  try {
    if (!sl.isRegistered<PlacePhotosCubit>()) return;
    unawaited(sl<PlacePhotosCubit>().request(ids).catchError((Object _) {}));
  } on Object {
    // bỏ qua
  }
}

/// Tải trước ảnh đã có sẵn trên máy chủ cho các địa điểm quanh [center] (gọi mỗi khi có vị trí mới; bộ tải trước tự
/// quyết định có chạy thật hay không).
void prefetchNearbyPlacePhotos(LatLng center) {
  try {
    if (!sl.isRegistered<PlacePhotoPrefetcher>()) return;
    unawaited(
      sl<PlacePhotoPrefetcher>().onLocation(center).catchError((Object _) {}),
    );
  } on Object {
    // bỏ qua
  }
}

/// Cung cấp bộ nhớ ảnh cho [child] (bottom sheet nằm dưới Navigator nên không thấy provider của ứng dụng).
Widget withPlacePhotos(Widget child) {
  try {
    if (sl.isRegistered<PlacePhotosCubit>()) {
      return BlocProvider<PlacePhotosCubit>.value(
        value: sl<PlacePhotosCubit>(),
        child: child,
      );
    }
  } on Object {
    // trả về child không có ảnh
  }
  return child;
}
