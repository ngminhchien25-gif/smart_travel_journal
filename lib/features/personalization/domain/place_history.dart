import 'dart:math' as math;

import '../../notes/domain/entities/note_category.dart';
import '../../places/domain/entities/place_event.dart';
import 'history_weights.dart';

const List<String> kTimeSlots = <String>['morning', 'noon', 'afternoon', 'evening', 'night'];

/// Lịch sử của MỘT địa điểm, gộp sẵn theo loại sự kiện và khung giờ.
///
/// Phân rã theo thời gian được cài đặt chính xác mà không cần giữ từng sự kiện: mọi đại lượng được
/// "neo" tại [lastAt]; khi có sự kiện mới, các đại lượng cũ được nhân với hệ số phân rã của khoảng
/// thời gian đã trôi qua, rồi cộng sự kiện mới. Khi đọc ở thời điểm `now` thì nhân thêm hệ số từ
/// [lastAt] đến `now`. Nhờ vậy điểm đọc ra luôn bằng tổng `trọng số × 0,5^(tuổi/30 ngày)` của từng sự kiện.
class PlaceHistoryEntry {
  const PlaceHistoryEntry({
    required this.placeId,
    required this.lastAt,
    this.category,
    this.counts = const <String, double>{},
    this.slots = const <String, double>{},
    this.visits = 0,
    this.events = 0,
  });

  /// Mục mới, chưa có sự kiện nào.
  factory PlaceHistoryEntry.empty(String placeId, DateTime at, {NoteCategory? category}) =>
      PlaceHistoryEntry(placeId: placeId, lastAt: at.toUtc(), category: category);

  final String placeId;
  final NoteCategory? category;

  /// Số sự kiện đã phân rã, theo tên loại sự kiện (`PlaceEventType.wire`), neo tại [lastAt].
  final Map<String, double> counts;

  /// Trọng số dương đã phân rã theo khung giờ, neo tại [lastAt].
  final Map<String, double> slots;

  /// UTC. Mốc neo: sự kiện mới nhất đã ghi.
  final DateTime lastAt;

  /// Số lượt ghé thật (không phân rã), dùng để hiện lý do.
  final int visits;

  /// Tổng số sự kiện đã ghi (không phân rã).
  final int events;

  PlaceHistoryEntry applied(PlaceEvent event, {NoteCategory? category}) {
    final DateTime at = event.occurredAt.toUtc();
    final DateTime anchor = at.isAfter(lastAt) ? at : lastAt;
    final double oldFactor = decayFactor(anchor.difference(lastAt));
    final double newFactor = decayFactor(anchor.difference(at));

    final Map<String, double> nextCounts = <String, double>{
      for (final MapEntry<String, double> kv in counts.entries) kv.key: kv.value * oldFactor,
    };
    nextCounts[event.type.wire] = (nextCounts[event.type.wire] ?? 0.0) + newFactor;

    final Map<String, double> nextSlots = <String, double>{
      for (final MapEntry<String, double> kv in slots.entries) kv.key: kv.value * oldFactor,
    };
    final double w = kEventWeights[event.type] ?? 0.0;
    if (w > 0) {
      final String slot = kTimeSlots.contains(event.timeSlot)
          ? event.timeSlot!
          : timeSlotName(at.toLocal().hour);
      nextSlots[slot] = (nextSlots[slot] ?? 0.0) + w * newFactor;
    }

    return PlaceHistoryEntry(
      placeId: placeId,
      category: category ?? this.category,
      counts: nextCounts,
      slots: nextSlots,
      lastAt: anchor,
      visits: visits + (event.type == PlaceEventType.visit ? 1 : 0),
      events: events + 1,
    );
  }

  double _weighted(DateTime now, bool Function(double weight) pick) {
    final double f = decayFactor(now.toUtc().difference(lastAt));
    double sum = 0.0;
    counts.forEach((String wire, double n) {
      final PlaceEventType? t = PlaceEventType.fromWire(wire);
      final double w = t == null ? 0.0 : (kEventWeights[t] ?? 0.0);
      if (pick(w)) sum += n * w;
    });
    return sum * f;
  }

  /// Tổng trọng số dương (đã phân rã) tại thời điểm [now].
  double positive(DateTime now) => _weighted(now, (double w) => w > 0);

  /// Tổng trọng số âm (đã phân rã), là số <= 0.
  double negative(DateTime now) => _weighted(now, (double w) => w < 0);

  /// Điểm của địa điểm: `dismiss` trừ điểm nhưng không xuống dưới 0.
  double score(DateTime now) => math.max(0.0, positive(now) + negative(now));

  /// Trọng số dương (đã phân rã) trong khung giờ [slot].
  double slotWeight(String slot, DateTime now) =>
      (slots[slot] ?? 0.0) * decayFactor(now.toUtc().difference(lastAt));

  Map<String, Object?> toJson() => <String, Object?>{
        'id': placeId,
        if (category != null) 'cat': category!.id,
        'c': counts,
        's': slots,
        'last': lastAt.millisecondsSinceEpoch,
        'v': visits,
        'n': events,
      };

  /// Null nếu dữ liệu hỏng (không ném lỗi).
  static PlaceHistoryEntry? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final Object? id = json['id'];
    final Object? last = json['last'];
    if (id is! String || id.isEmpty || last is! int) return null;

    Map<String, double>? readMap(Object? raw) {
      if (raw is! Map) return null;
      final Map<String, double> out = <String, double>{};
      for (final MapEntry<Object?, Object?> kv in raw.entries) {
        final Object? k = kv.key;
        final Object? v = kv.value;
        if (k is! String || v is! num) return null;
        final double d = v.toDouble();
        if (!d.isFinite || d < 0) return null;
        out[k] = d;
      }
      return out;
    }

    final Map<String, double>? counts = readMap(json['c']);
    final Map<String, double>? slots = readMap(json['s']);
    if (counts == null || slots == null) return null;
    final Object? visits = json['v'];
    final Object? events = json['n'];
    final Object? cat = json['cat'];
    NoteCategory? category;
    if (cat is String) {
      for (final NoteCategory c in NoteCategory.values) {
        if (c.id == cat) category = c;
      }
    }
    return PlaceHistoryEntry(
      placeId: id,
      category: category,
      counts: counts,
      slots: slots,
      lastAt: DateTime.fromMillisecondsSinceEpoch(last, isUtc: true),
      visits: visits is int && visits >= 0 ? visits : 0,
      events: events is int && events >= 0 ? events : 0,
    );
  }
}
