import 'package:hive/hive.dart';

/// Tùy chọn của việc ghi hành trình, lưu trên máy.
abstract interface class TrackingPrefs {
  /// Giữ màn hình luôn sáng khi đang ghi hành trình. Mặc định bật.
  bool get keepScreenOn;

  Future<void> setKeepScreenOn(bool value);

  /// Đã từng hỏi quyền "không tối ưu pin" chưa (chỉ hỏi một lần, tránh làm phiền).
  bool get askedBatteryOptimization;

  Future<void> markAskedBatteryOptimization();

  /// Đã hiện hướng dẫn "để định vị không bị ngắt" một lần chưa.
  bool get shownGpsGuide;

  Future<void> markShownGpsGuide();
}

class HiveTrackingPrefs implements TrackingPrefs {
  HiveTrackingPrefs(this._box);

  static const String boxName = 'tracking_prefs';
  static const String _keepScreenOnKey = 'keep_screen_on';
  static const String _askedBatteryKey = 'asked_battery_optimization';
  static const String _shownGuideKey = 'shown_gps_guide';

  final Box<bool> _box;

  static Future<HiveTrackingPrefs> open() async => HiveTrackingPrefs(await Hive.openBox<bool>(boxName));

  /// Hộp đã mở sẵn thì trả về, chưa mở thì null. Không tự mở: giao diện dùng cách này để không đụng Hive khi
  /// Hive chưa khởi tạo (ví dụ trong test giao diện đơn lẻ). Ứng dụng mở sẵn hộp lúc khởi động (initPersonalization).
  static HiveTrackingPrefs? ifOpen() =>
      Hive.isBoxOpen(boxName) ? HiveTrackingPrefs(Hive.box<bool>(boxName)) : null;

  @override
  bool get keepScreenOn => _box.get(_keepScreenOnKey, defaultValue: true) ?? true;

  @override
  Future<void> setKeepScreenOn(bool value) => _box.put(_keepScreenOnKey, value);

  @override
  bool get askedBatteryOptimization => _box.get(_askedBatteryKey, defaultValue: false) ?? false;

  @override
  Future<void> markAskedBatteryOptimization() => _box.put(_askedBatteryKey, true);

  @override
  bool get shownGpsGuide => _box.get(_shownGuideKey, defaultValue: false) ?? false;

  @override
  Future<void> markShownGpsGuide() => _box.put(_shownGuideKey, true);
}
