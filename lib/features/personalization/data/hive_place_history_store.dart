import 'dart:convert';

import 'package:hive/hive.dart';

import '../../notes/domain/entities/note_category.dart';
import '../../places/domain/entities/place_event.dart';
import '../domain/hive_safe_key.dart';
import '../domain/place_history.dart';
import '../domain/place_history_store.dart';

class _Ranked {
  const _Ranked(this.key, this.score, this.lastMs);

  final String key;
  final double score;
  final int lastMs;
}

/// Lưu lịch sử bằng Hive (chuỗi JSON, không cần adapter). Khóa là mã địa điểm.
/// Giữ tối đa [maxEntries] địa điểm: vượt thì bỏ những nơi có điểm thấp nhất (mục hỏng bỏ trước).
class HivePlaceHistoryStore implements PlaceHistoryStore {
  HivePlaceHistoryStore(this._box, {this.maxEntries = 5000, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final Box<String> _box;
  final int maxEntries;
  final DateTime Function() _clock;

  PlaceHistoryEntry? _parse(String? raw) {
    if (raw == null) return null;
    try {
      return PlaceHistoryEntry.tryFromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> record(PlaceEvent event, {NoteCategory? category}) async {
    final String key = event.placeId;
    if (!isHiveSafeKey(key)) return;
    final PlaceHistoryEntry base = _parse(_box.get(key)) ??
        PlaceHistoryEntry.empty(key, event.occurredAt, category: category);
    final PlaceHistoryEntry next = base.applied(event, category: category);
    await _box.put(key, jsonEncode(next.toJson()));
    await _trim();
  }

  Future<void> _trim() async {
    if (_box.length <= maxEntries) return;
    final DateTime now = _clock().toUtc();
    final List<_Ranked> ranked = <_Ranked>[];
    for (final Object? k in _box.keys) {
      if (k is! String) continue;
      final PlaceHistoryEntry? e = _parse(_box.get(k));
      ranked.add(e == null
          ? _Ranked(k, -1, 0)
          : _Ranked(k, e.score(now), e.lastAt.millisecondsSinceEpoch));
    }
    ranked.sort((_Ranked a, _Ranked b) {
      final int byScore = a.score.compareTo(b.score);
      return byScore != 0 ? byScore : a.lastMs.compareTo(b.lastMs);
    });
    final int drop = ranked.length - maxEntries;
    if (drop <= 0) return;
    await _box.deleteAll(ranked.take(drop).map((_Ranked r) => r.key));
  }

  @override
  List<PlaceHistoryEntry> all() {
    final List<PlaceHistoryEntry> out = <PlaceHistoryEntry>[];
    for (final String raw in _box.values) {
      final PlaceHistoryEntry? e = _parse(raw);
      if (e != null) out.add(e);
    }
    return out;
  }

  /// Xóa các mục hỏng (không đọc được). Trả về số mục đã xóa. Gọi một lần khi khởi động.
  Future<int> purgeCorrupt() async {
    final List<Object?> bad = <Object?>[
      for (final Object? k in _box.keys)
        if (_parse(_box.get(k)) == null) k,
    ];
    if (bad.isNotEmpty) await _box.deleteAll(bad);
    return bad.length;
  }

  @override
  Future<void> clear() async {
    await _box.clear();
  }
}
