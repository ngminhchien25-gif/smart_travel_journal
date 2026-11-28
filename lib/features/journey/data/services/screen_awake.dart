import 'package:wakelock_plus/wakelock_plus.dart';

/// Giữ màn hình luôn sáng. Tách thành giao diện để test không cần plugin.
abstract interface class ScreenAwake {
  Future<void> enable();

  Future<void> disable();
}

class WakelockScreenAwake implements ScreenAwake {
  const WakelockScreenAwake();

  @override
  Future<void> enable() => WakelockPlus.enable();

  @override
  Future<void> disable() => WakelockPlus.disable();
}
