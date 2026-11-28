import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:smart_travel_journal/features/journey/data/services/tracking_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tracking_prefs_test');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('mặc định: giữ sáng màn hình bật, chưa hỏi quyền pin', () async {
    final HiveTrackingPrefs p = await HiveTrackingPrefs.open();

    expect(p.keepScreenOn, isTrue);
    expect(p.askedBatteryOptimization, isFalse);
    expect(p.shownGpsGuide, isFalse);
  });

  test('đặt giữ sáng màn hình rồi mở lại vẫn nhớ', () async {
    final HiveTrackingPrefs p = await HiveTrackingPrefs.open();
    await p.setKeepScreenOn(false);
    await Hive.box<bool>(HiveTrackingPrefs.boxName).close();

    final HiveTrackingPrefs again = await HiveTrackingPrefs.open();

    expect(again.keepScreenOn, isFalse);
  });

  test('đánh dấu đã hỏi quyền pin', () async {
    final HiveTrackingPrefs p = await HiveTrackingPrefs.open();

    await p.markAskedBatteryOptimization();

    expect(p.askedBatteryOptimization, isTrue);
  });

  test('đánh dấu đã hiện hướng dẫn GPS', () async {
    final HiveTrackingPrefs p = await HiveTrackingPrefs.open();

    await p.markShownGpsGuide();

    expect(p.shownGpsGuide, isTrue);
  });

  test('ifOpen: chưa mở thì null (không tự mở), mở rồi thì dùng được', () async {
    expect(HiveTrackingPrefs.ifOpen(), isNull);

    await HiveTrackingPrefs.open();

    expect(HiveTrackingPrefs.ifOpen(), isNotNull);
    expect(HiveTrackingPrefs.ifOpen()!.keepScreenOn, isTrue);
  });
}
