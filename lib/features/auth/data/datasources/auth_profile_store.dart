import 'package:hive/hive.dart';

import '../../domain/entities/auth_user.dart';

abstract interface class AuthProfileStore {
  Future<AuthUser?> read();
  Future<void> save(AuthUser user);
  Future<void> clear();
}

class HiveAuthProfileStore implements AuthProfileStore {
  HiveAuthProfileStore(this._box);

  final Box<String> _box;

  static const String _idKey = 'id';
  static const String _emailKey = 'email';
  static const String _nameKey = 'name';

  @override
  Future<AuthUser?> read() async {
    final String? id = _box.get(_idKey);
    final String? email = _box.get(_emailKey);
    if (id == null || email == null) return null;
    return AuthUser(id: id, email: email, displayName: _box.get(_nameKey));
  }

  @override
  Future<void> save(AuthUser user) async {
    await _box.put(_idKey, user.id);
    await _box.put(_emailKey, user.email);
    if (user.displayName == null) {
      await _box.delete(_nameKey);
    } else {
      await _box.put(_nameKey, user.displayName!);
    }
  }

  @override
  Future<void> clear() => _box.deleteAll(<String>[_idKey, _emailKey, _nameKey]);
}