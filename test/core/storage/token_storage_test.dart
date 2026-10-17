import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:smart_travel_journal/core/storage/token_storage.dart';

void main() {
  late Directory dir;
  late Box<String> box;
  late HiveTokenStorage storage;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('token_storage_test');
    Hive.init(dir.path);
    box = await Hive.openBox<String>('auth_test');
    storage = HiveTokenStorage(box);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  test('lưu rồi đọc lại hai token', () async {
    await storage.save(accessToken: 'a', refreshToken: 'r');
    expect(await storage.readAccessToken(), 'a');
    expect(await storage.readRefreshToken(), 'r');
  });

  test('clear xóa cả hai', () async {
    await storage.save(accessToken: 'a', refreshToken: 'r');
    await storage.clear();
    expect(await storage.readAccessToken(), isNull);
    expect(await storage.readRefreshToken(), isNull);
  });

  test('watchHasSession báo true khi đăng nhập và false khi token bị xóa', () async {
    final List<bool> events = <bool>[];
    final sub = storage.watchHasSession().listen(events.add);

    await storage.save(accessToken: 'a', refreshToken: 'r');
    await pumpEventQueue();
    await storage.clear();
    await pumpEventQueue();

    expect(events, <bool>[true, false]);
    await sub.cancel();
  });

  test('làm mới token (đổi giá trị) không phát sự kiện thừa', () async {
    await storage.save(accessToken: 'a1', refreshToken: 'r1');
    final List<bool> events = <bool>[];
    final sub = storage.watchHasSession().listen(events.add);

    await storage.save(accessToken: 'a2', refreshToken: 'r2');
    await pumpEventQueue();

    expect(events, <bool>[true]);
    await sub.cancel();
  });

  test('chỉ có access token mà thiếu refresh token: chưa tính là có phiên', () async {
    final List<bool> events = <bool>[];
    final sub = storage.watchHasSession().listen(events.add);

    await box.put('access_token', 'a');
    await pumpEventQueue();

    expect(events, <bool>[false]);
    await sub.cancel();
  });
}