import 'package:latlong2/latlong.dart';

/// Tải trước ảnh đã có sẵn trên máy chủ cho các địa điểm quanh người dùng, để mở chi tiết là thấy ảnh ngay.
///
/// Gọi [onLocation] mỗi khi có vị trí mới; chỉ chạy thật khi người dùng đã di chuyển ít nhất [minMoveM] mét hoặc đã
/// qua [minInterval] kể từ lần chạy trước. Không chạy chồng. Mọi lỗi đều bị nuốt: tải trước chỉ là phần phụ.
///
/// [nearestPlaceIds] chỉ được dùng dữ liệu địa điểm đã lưu trên máy (không gọi Overpass). [prefetch] thường là
/// `PlacePhotosCubit.prefetch`.
class PlacePhotoPrefetcher {
  PlacePhotoPrefetcher({
    required this.nearestPlaceIds,
    required this.prefetch,
    DateTime Function()? clock,
    this.minMoveM = 300,
    this.minInterval = const Duration(minutes: 10),
    this.limit = 60,
  }) : _clock = clock ?? DateTime.now;

  final Future<List<String>> Function(LatLng center, int limit) nearestPlaceIds;
  final Future<void> Function(List<String> ids) prefetch;
  final DateTime Function() _clock;
  final double minMoveM;
  final Duration minInterval;
  final int limit;

  static const Distance _distance = Distance();

  LatLng? _lastCenter;
  DateTime? _lastRun;
  bool _running = false;

  /// Hoàn tất khi lần tải trước (nếu có) xong. Không bao giờ ném lỗi.
  Future<void> onLocation(LatLng center) async {
    if (_running || !_due(center)) return;
    _running = true;
    _lastCenter = center;
    _lastRun = _clock();
    try {
      final List<String> ids = await nearestPlaceIds(center, limit);
      if (ids.isEmpty) return;
      await prefetch(ids.length > limit ? ids.sublist(0, limit) : ids);
    } on Object {
      // bỏ qua: lần di chuyển hoặc lần hẹn giờ sau sẽ thử lại
    } finally {
      _running = false;
    }
  }

  bool _due(LatLng center) {
    final LatLng? last = _lastCenter;
    final DateTime? at = _lastRun;
    if (last == null || at == null) return true;
    if (_clock().difference(at) >= minInterval) return true;
    return _distance.as(LengthUnit.Meter, last, center) >= minMoveM;
  }
}
