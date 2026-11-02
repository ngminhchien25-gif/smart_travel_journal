// test/core/storage/secure_token_storage_test.dart
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/core/storage/secure_key_value_store.dart';
import 'package:smart_travel_journal/core/storage/secure_token_storage.dart';
import 'package:smart_travel_journal/core/storage/token_storage.dart';

class MemoryStore implements SecureKeyValueStore {
  final Map<String, String> data = <String, String>{};
  bool failRead = false;
  bool failWrite = false;

  @override
  Future<String?> read(String key) async {
    if (failRead) throw StateError('Keystore không giải mã được');
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrite) throw StateError('Keystore lỗi');
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async => data.remove(key);
}

class FakeLegacy implements TokenStorage {
  FakeLegacy({this.access, this.refresh});

  String? access;
  String? refresh;

  @override
  Future<String?> readAccessToken() async => access;

  @override
  Future<String?> readRefreshToken() async => refresh;

  @override
  Future<void> save({
    required String accessToken,
    required String refreshToken,
  }) async {
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<void> clear() async {
    access = null;
    refresh = null;
  }

  @override
  Stream<bool> watchHasSession() => const Stream<bool>.empty();
}

void main() {
  late MemoryStore store;
  late SecureTokenStorage tokens;

  setUp(() {
    store = MemoryStore();
    tokens = SecureTokenStorage(store);
  });

  test('lưu rồi đọc lại cả hai token', () async {
    await tokens.save(accessToken: 'a1', refreshToken: 'r1');

    expect(await tokens.readAccessToken(), 'a1');
    expect(await tokens.readRefreshToken(), 'r1');
  });

  test('xóa: không còn token nào', () async {
    await tokens.save(accessToken: 'a1', refreshToken: 'r1');

    await tokens.clear();

    expect(await tokens.readAccessToken(), isNull);
    expect(await tokens.readRefreshToken(), isNull);
  });

  test('báo có phiên sau khi lưu và hết phiên sau khi xóa', () async {
    final List<bool> seen = <bool>[];
    final StreamSubscription<bool> sub = tokens.watchHasSession().listen(
      seen.add,
    );

    await tokens.save(accessToken: 'a', refreshToken: 'r');
    await tokens.clear();
    await pumpEventQueue();
    await sub.cancel();

    expect(seen, <bool>[true, false]);
  });

  test('không phát lại cùng một trạng thái liên tiếp', () async {
    final List<bool> seen = <bool>[];
    final StreamSubscription<bool> sub = tokens.watchHasSession().listen(
      seen.add,
    );

    await tokens.save(accessToken: 'a', refreshToken: 'r');
    await tokens.save(accessToken: 'a2', refreshToken: 'r2');
    await pumpEventQueue();
    await sub.cancel();

    expect(seen, <bool>[true]);
  });

  test(
    'Keystore không đọc được: coi như chưa đăng nhập, không ném lỗi',
    () async {
      await tokens.save(accessToken: 'a', refreshToken: 'r');
      store.failRead = true;

      expect(await tokens.readAccessToken(), isNull);
      expect(await tokens.readRefreshToken(), isNull);
    },
  );

  group('chuyển từ kho cũ', () {
    test('chép cả hai token sang kho mới rồi xóa kho cũ', () async {
      final FakeLegacy legacy = FakeLegacy(access: 'a', refresh: 'r');

      final bool moved = await tokens.migrateFrom(legacy);

      expect(moved, isTrue);
      expect(await tokens.readAccessToken(), 'a');
      expect(await tokens.readRefreshToken(), 'r');
      expect(legacy.access, isNull);
      expect(legacy.refresh, isNull);
    });

    test('kho cũ trống: không làm gì', () async {
      expect(await tokens.migrateFrom(FakeLegacy()), isFalse);
      expect(await tokens.readAccessToken(), isNull);
    });

    test('kho mới đã có token: không ghi đè, nhưng vẫn xóa bản cũ', () async {
      await tokens.save(accessToken: 'moi', refreshToken: 'moi-r');
      final FakeLegacy legacy = FakeLegacy(access: 'cu', refresh: 'cu-r');

      final bool moved = await tokens.migrateFrom(legacy);

      expect(moved, isFalse);
      expect(await tokens.readAccessToken(), 'moi');
      expect(legacy.access, isNull);
    });

    test(
      'kho cũ chỉ có một token: không chuyển (không đủ để dùng) và xóa luôn',
      () async {
        final FakeLegacy legacy = FakeLegacy(access: 'a');

        final bool moved = await tokens.migrateFrom(legacy);

        expect(moved, isFalse);
        expect(await tokens.readAccessToken(), isNull);
        expect(legacy.access, isNull);
      },
    );

    test('ghi vào kho mới lỗi: giữ nguyên kho cũ để thử lại lần sau', () async {
      store.failWrite = true;
      final FakeLegacy legacy = FakeLegacy(access: 'a', refresh: 'r');

      final bool moved = await tokens.migrateFrom(legacy);

      expect(moved, isFalse);
      expect(legacy.access, 'a');
      expect(legacy.refresh, 'r');
    });
  });
}
