import 'package:flutter/material.dart';

import '../../data/services/tracking_prefs.dart';

/// Công tắc "Giữ màn hình luôn sáng khi ghi hành trình". Thả vào màn hình cài đặt bất kỳ.
class KeepScreenOnTile extends StatefulWidget {
  const KeepScreenOnTile({super.key, this.loadPrefs});

  /// Chỉ để test: thay cho việc mở hộp Hive.
  final Future<TrackingPrefs?> Function()? loadPrefs;

  @override
  State<KeepScreenOnTile> createState() => _KeepScreenOnTileState();
}

class _KeepScreenOnTileState extends State<KeepScreenOnTile> {
  TrackingPrefs? _prefs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Future<TrackingPrefs?> Function() load =
          widget.loadPrefs ?? () async => HiveTrackingPrefs.ifOpen();
      final TrackingPrefs? p = await load();
      if (mounted && p != null) setState(() => _prefs = p);
    } catch (_) {
      // không mở được: để công tắc ở trạng thái chờ
    }
  }

  @override
  Widget build(BuildContext context) {
    final TrackingPrefs? prefs = _prefs;
    if (prefs == null) return const SizedBox.shrink(); // chưa mở được kho cài đặt (hoặc đang tải): không hiện
    return SwitchListTile(
      secondary: const Icon(Icons.screen_lock_portrait_outlined),
      title: const Text('Giữ màn hình luôn sáng khi ghi hành trình'),
      subtitle: const Text(
        'Giúp định vị không bị ngắt, nhưng tốn pin hơn. Tắt nếu bạn muốn tiết kiệm pin '
        '(ứng dụng vẫn ghi khi màn hình tắt nếu máy cho phép chạy nền).',
      ),
      value: prefs.keepScreenOn,
      onChanged: (bool v) async {
        await prefs.setKeepScreenOn(v);
        if (mounted) setState(() {});
      },
    );
  }
}
