import 'dart:convert';

import 'package:hive/hive.dart';

import '../domain/fix_stats.dart';

class HiveFixStatsStore implements FixStatsStore {
  HiveFixStatsStore(this._box);

  final Box<String> _box;

  static String _key(String id) => 'fix:$id';

  @override
  FixStats? read(String journeyId) {
    final String? raw = _box.get(_key(journeyId));
    if (raw == null) return null;
    try {
      return FixStats.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> save(String journeyId, FixStats stats) =>
      _box.put(_key(journeyId), jsonEncode(stats.toJson()));
}
