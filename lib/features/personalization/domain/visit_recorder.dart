import 'hive_safe_key.dart';

/// Nhớ những (địa điểm, ngày) đã ghi lượt ghé, để một ngày chỉ ghi một lần dù mở lại nhật ký nhiều lần.
abstract interface class VisitDayStore {
  bool has(String key);

  Future<void> add(String key);

  /// Lần gần nhất người dùng xóa lịch sử. Điểm dừng bắt đầu trước mốc này không được ghi lại,
  /// để mở lại nhật ký cũ không làm sống lại lịch sử đã xóa.
  DateTime? get clearedAt;

  Future<void> clear(DateTime at);
}

/// Biến điểm dừng của Nhật ký tự động thành tín hiệu ngầm `visit` ("đã thật sự tới").
/// - Chỉ điểm dừng đã gắn một địa điểm OSM (có mã) mới được gọi vào đây; điểm dừng chỉ có ghi chú thì không.
/// - Tối đa một lần cho mỗi (địa điểm, ngày).
/// - Điểm dừng ngắn hơn [minStay] không tính là ghé.
class VisitRecorder {
  VisitRecorder({
    required VisitDayStore days,
    required Future<void> Function(String placeId, DateTime at) log,
    this.minStay = const Duration(minutes: 10),
  })  : _days = days,
        _log = log;

  final VisitDayStore _days;
  final Future<void> Function(String placeId, DateTime at) _log;
  final Duration minStay;

  static String dayKey(String placeId, DateTime at) {
    final DateTime l = at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '$placeId|${l.year}-${two(l.month)}-${two(l.day)}';
  }

  /// True nếu đã ghi một lượt ghé mới.
  Future<bool> recordStay({
    required String placeId,
    required DateTime startedAt,
    required Duration stayed,
  }) async {
    try {
      if (stayed < minStay) return false;
      final String key = dayKey(placeId, startedAt);
      if (!isHiveSafeKey(key)) return false;
      final DateTime? cleared = _days.clearedAt;
      if (cleared != null && startedAt.isBefore(cleared)) return false;
      if (_days.has(key)) return false;
      await _days.add(key);
      await _log(placeId, startedAt);
      return true;
    } on Object {
      return false;
    }
  }
}
