import 'dart:convert';

import 'package:hive/hive.dart';

import '../domain/entities/place_event.dart';
import '../domain/repositories/place_event_store.dart';

/// Lưu hàng đợi sự kiện bằng Hive (chuỗi JSON). Khóa có dạng "<thời gian 15 chữ số>_<id>" để sắp theo thời gian.
/// Giữ tối đa [maxPending] mục mỗi hộp: nếu vượt thì bỏ các mục cũ nhất, để không phình dung lượng khi ngoại tuyến lâu.
class HivePlaceEventStore implements PlaceEventStore {
  HivePlaceEventStore({
    required Box<String> events,
    required Box<String> searches,
    this.maxPending = 2000,
  })  : _events = events,
        _searches = searches;

  final Box<String> _events;
  final Box<String> _searches;
  final int maxPending;

  static String _key(DateTime at, String id) =>
      '${at.toUtc().millisecondsSinceEpoch.toString().padLeft(15, '0')}_$id';

  static String _idOf(String key) {
    final int i = key.indexOf('_');
    return i < 0 ? key : key.substring(i + 1);
  }

  Future<void> _trim(Box<String> box) async {
    if (box.length <= maxPending) return;
    final List<String> keys = box.keys.cast<String>().toList()..sort();
    await box.deleteAll(keys.take(box.length - maxPending));
  }

  Future<List<T>> _read<T>(
    Box<String> box,
    int limit,
    T? Function(Object?) parse,
  ) async {
    final List<String> keys = box.keys.cast<String>().toList()..sort();
    final List<T> out = <T>[];
    final List<String> corrupt = <String>[];
    for (final String key in keys) {
      if (out.length >= limit) break;
      T? item;
      try {
        item = parse(jsonDecode(box.get(key) ?? ''));
      } on FormatException {
        item = null;
      }
      if (item == null) {
        corrupt.add(key);
      } else {
        out.add(item);
      }
    }
    // Mục hỏng không bao giờ gửi được: xóa để không chiếm chỗ mãi.
    if (corrupt.isNotEmpty) await box.deleteAll(corrupt);
    return out;
  }

  Future<void> _removeIds(Box<String> box, Iterable<String> ids) async {
    final Set<String> wanted = ids.toSet();
    if (wanted.isEmpty) return;
    final List<String> keys = box.keys
        .cast<String>()
        .where((String k) => wanted.contains(_idOf(k)))
        .toList();
    await box.deleteAll(keys);
  }

  @override
  Future<void> addEvent(PlaceEvent event) async {
    await _events.put(_key(event.occurredAt, event.id), jsonEncode(event.toJson()));
    await _trim(_events);
  }

  @override
  Future<List<PlaceEvent>> pendingEvents(int limit) =>
      _read<PlaceEvent>(_events, limit, PlaceEvent.tryFromJson);

  @override
  Future<void> removeEvents(Iterable<String> ids) => _removeIds(_events, ids);

  @override
  Future<void> addSearch(PlaceSearchEvent event) async {
    await _searches.put(_key(event.occurredAt, event.id), jsonEncode(event.toJson()));
    await _trim(_searches);
  }

  @override
  Future<List<PlaceSearchEvent>> pendingSearches(int limit) =>
      _read<PlaceSearchEvent>(_searches, limit, PlaceSearchEvent.tryFromJson);

  @override
  Future<void> removeSearches(Iterable<String> ids) => _removeIds(_searches, ids);

  @override
  Future<void> clear() async {
    await _events.clear();
    await _searches.clear();
  }
}
