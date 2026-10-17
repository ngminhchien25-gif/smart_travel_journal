import 'package:hive/hive.dart';

import '../../domain/sync_ports.dart';

class SyncMetaStore implements SyncMeta {
  SyncMetaStore(this._box);

  final Box<String> _box;

  static const String _cursorKey = 'pull_cursor';
  static const String _lastSyncKey = 'last_sync_ms';

  @override
  String? readCursor() => _box.get(_cursorKey);

  @override
  Future<void> saveCursor(String cursor) => _box.put(_cursorKey, cursor);

  @override
  DateTime? lastSync() {
    final int? ms = int.tryParse(_box.get(_lastSyncKey) ?? '');
    return ms == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  @override
  Future<void> saveLastSync(DateTime at) =>
      _box.put(_lastSyncKey, at.toUtc().millisecondsSinceEpoch.toString());

  @override
  Future<void> clear() => _box.deleteAll(<String>[_cursorKey, _lastSyncKey]);
}