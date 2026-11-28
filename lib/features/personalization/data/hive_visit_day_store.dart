import 'package:hive/hive.dart';

import '../domain/visit_recorder.dart';

class HiveVisitDayStore implements VisitDayStore {
  HiveVisitDayStore(this._box);

  final Box<String> _box;

  static const String _clearedKey = '_cleared_at';

  @override
  bool has(String key) => _box.containsKey(key);

  @override
  Future<void> add(String key) => _box.put(key, '1');

  @override
  DateTime? get clearedAt {
    final int? ms = int.tryParse(_box.get(_clearedKey) ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  @override
  Future<void> clear(DateTime at) async {
    await _box.clear();
    await _box.put(_clearedKey, at.toUtc().millisecondsSinceEpoch.toString());
  }
}
