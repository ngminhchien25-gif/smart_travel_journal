import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../data/services/tracking_prefs.dart';

/// Hướng dẫn để máy không tự ngắt định vị khi tắt màn hình (Xiaomi/HyperOS/MIUI, Oppo, Vivo, Samsung...).
/// Hệ thống không cho ứng dụng tự đặt các mục này, nên chỉ có thể hướng dẫn và mở trang cài đặt ứng dụng.
Future<void> showGpsReliabilityGuide(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: const Text('Để định vị không bị ngắt'),
      content: const SingleChildScrollView(
        child: Text(
          'Một số máy (nhất là Xiaomi) tự ngắt ứng dụng chạy nền sau vài phút tắt màn hình. Hãy đặt:\n\n'
          '1. Cài đặt ứng dụng → Tiết kiệm pin (Battery saver): chọn "Không hạn chế".\n'
          '2. Bật "Tự khởi động" (Autostart) cho ứng dụng.\n'
          '3. Mở màn hình ứng dụng gần đây, nhấn giữ thẻ ứng dụng rồi chọn "Khóa" để không bị dọn.\n'
          '4. Cho phép thông báo và vị trí "Luôn cho phép" nếu máy hỏi.\n\n'
          'Tên mục có thể khác nhau tùy hãng máy.',
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Đã hiểu')),
        FilledButton(
          onPressed: () async {
            await openAppSettings();
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
          child: const Text('Mở cài đặt ứng dụng'),
        ),
      ],
    ),
  );
}

/// Hiện hướng dẫn đúng một lần (lần đầu bắt đầu ghi hành trình), chỉ trên Android. Không bao giờ ném lỗi.
Future<void> maybeShowGpsGuide(
  BuildContext context, {
  Future<TrackingPrefs?> Function()? loadPrefs,
  bool? isAndroid,
}) async {
  try {
    if (!(isAndroid ?? defaultTargetPlatform == TargetPlatform.android)) return;
    final Future<TrackingPrefs?> Function() load = loadPrefs ?? () async => HiveTrackingPrefs.ifOpen();
    final TrackingPrefs? prefs = await load();
    if (prefs == null || prefs.shownGpsGuide) return;
    await prefs.markShownGpsGuide();
    if (!context.mounted) return;
    await showGpsReliabilityGuide(context);
  } catch (_) {
    // hướng dẫn chỉ là phần phụ
  }
}
