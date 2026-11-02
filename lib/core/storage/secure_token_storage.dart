import 'dart:async';

import 'secure_key_value_store.dart';
import 'token_storage.dart';

class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage(this._store);

  static const String _accessKey = 'access_token';
  static const String _refreshKey = 'refresh_token';

  final SecureKeyValueStore _store;
  final StreamController<bool> _session = StreamController<bool>.broadcast();

  Future<String?> _read(String key) async {
    try {
      return await _store.read(key);
    } on Object {
      return null;
    }
  }

  @override
  Future<String?> readAccessToken() => _read(_accessKey);

  @override
  Future<String?> readRefreshToken() => _read(_refreshKey);

  @override
  Future<void> save({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _store.write(_accessKey, accessToken);
    await _store.write(_refreshKey, refreshToken);
    _session.add(true);
  }

  @override
  Future<void> clear() async {
    await _store.delete(_accessKey);
    await _store.delete(_refreshKey);
    _session.add(false);
  }

  @override
  Stream<bool> watchHasSession() => _session.stream.distinct();

  Future<bool> migrateFrom(TokenStorage legacy) async {
    final String? access = await legacy.readAccessToken();
    final String? refresh = await legacy.readRefreshToken();
    if (access == null && refresh == null) return false;

    bool moved = false;
    if (access != null && refresh != null && await readAccessToken() == null) {
      try {
        await save(accessToken: access, refreshToken: refresh);
        moved = true;
      } on Object {
        return false;
      }
    }
    await legacy.clear();
    return moved;
  }
}
