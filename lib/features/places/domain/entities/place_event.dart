import 'package:equatable/equatable.dart';

/// Loại tín hiệu người dùng để lại quanh một địa điểm. Tên gửi lên máy chủ nằm trong [wire].
enum PlaceEventType {
  impression('impression'),
  open('open'),
  save('save'),
  directions('directions'),
  dismiss('dismiss'),
  visit('visit'),
  searchClick('search_click');

  const PlaceEventType(this.wire);

  final String wire;

  static PlaceEventType? fromWire(Object? value) {
    for (final PlaceEventType t in values) {
      if (t.wire == value) return t;
    }
    return null;
  }
}

/// Khung giờ trong ngày, cùng quy tắc với máy chủ.
String timeSlotName(int hour) {
  if (hour >= 5 && hour < 10) return 'morning';
  if (hour >= 10 && hour < 14) return 'noon';
  if (hour >= 14 && hour < 18) return 'afternoon';
  if (hour >= 18 && hour < 22) return 'evening';
  return 'night';
}

class PlaceEvent extends Equatable {
  const PlaceEvent({
    required this.id,
    required this.placeId,
    required this.type,
    required this.occurredAt,
    this.timeSlot,
  });

  /// Do máy khách sinh (UUID), nên gửi lại nhiều lần không tạo bản ghi trùng.
  final String id;
  final String placeId;
  final PlaceEventType type;
  final DateTime occurredAt;
  final String? timeSlot;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'place_id': placeId,
        'type': type.wire,
        if (timeSlot != null) 'time_slot': timeSlot,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
      };

  /// Null nếu dữ liệu hỏng (không ném lỗi, để một mục hỏng không chặn cả hàng đợi).
  static PlaceEvent? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final Object? id = json['id'];
    final Object? placeId = json['place_id'];
    final PlaceEventType? type = PlaceEventType.fromWire(json['type']);
    final Object? at = json['occurred_at'];
    final Object? slot = json['time_slot'];
    if (id is! String || placeId is! String || type == null || at is! String) {
      return null;
    }
    final DateTime? when = DateTime.tryParse(at);
    if (when == null) return null;
    return PlaceEvent(
      id: id,
      placeId: placeId,
      type: type,
      occurredAt: when.toUtc(),
      timeSlot: slot is String ? slot : null,
    );
  }

  @override
  List<Object?> get props => <Object?>[id, placeId, type, occurredAt, timeSlot];
}

/// Một lần tìm kiếm của người dùng (nội dung câu tìm, ý định AI hiểu được nếu có).
class PlaceSearchEvent extends Equatable {
  const PlaceSearchEvent({
    required this.id,
    required this.query,
    required this.resultCount,
    required this.occurredAt,
    this.intent,
    this.clickedPlaceId,
  });

  final String id;
  final String query;
  final int resultCount;
  final DateTime occurredAt;
  final Map<String, Object?>? intent;
  final String? clickedPlaceId;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'query': query,
        if (intent != null) 'intent': intent,
        'result_count': resultCount,
        if (clickedPlaceId != null) 'clicked_place_id': clickedPlaceId,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
      };

  static PlaceSearchEvent? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final Object? id = json['id'];
    final Object? query = json['query'];
    final Object? count = json['result_count'];
    final Object? at = json['occurred_at'];
    final Object? intent = json['intent'];
    final Object? clicked = json['clicked_place_id'];
    if (id is! String || query is! String || count is! int || at is! String) {
      return null;
    }
    final DateTime? when = DateTime.tryParse(at);
    if (when == null) return null;
    return PlaceSearchEvent(
      id: id,
      query: query,
      resultCount: count,
      occurredAt: when.toUtc(),
      intent: intent is Map ? Map<String, Object?>.from(intent) : null,
      clickedPlaceId: clicked is String ? clicked : null,
    );
  }

  @override
  List<Object?> get props =>
      <Object?>[id, query, resultCount, occurredAt, intent, clickedPlaceId];
}
