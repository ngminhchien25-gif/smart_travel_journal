import 'package:hive/hive.dart';

abstract interface class TokenStorage {
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<void> save({
    required String accessToken,
    required String refreshToken,
  });
  Future<void> clear();

  Stream<bool> watchHasSession();
}

class HiveTokenStorage implements TokenStorage {
  HiveTokenStorage(this._box);

  final Box<String> _box;

  static const String _accessKey = 'access_token';
  static const String _refreshKey = 'refresh_token';

  @override
  Future<String?> readAccessToken() async => _box.get(_accessKey);

  @override
  Future<String?> readRefreshToken() async => _box.get(_refreshKey);

  @override
  Future<void> save({
    required String accessToken,
    required String refreshToken,
  }) {
    return _box.putAll(<String, String>{
      _accessKey: accessToken,
      _refreshKey: refreshToken,
    });
  }

  @override
  Future<void> clear() => _box.deleteAll(<String>[_accessKey, _refreshKey]);

  @override
  Stream<bool> watchHasSession() => _box
      .watch()
      .map((_) => _box.get(_accessKey) != null && _box.get(_refreshKey) != null)
      .distinct();
}