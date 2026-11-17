import 'dart:async';

import 'package:uuid/uuid.dart';

import 'entities/place_event.dart';
import 'repositories/place_event_store.dart';

abstract interface class PlaceEventSettings {
  /// Có lưu nội dung câu tìm kiếm lên máy chủ hay không. Mặc định bật.
  bool get uploadSearchText;

  Future<void> setUploadSearchText(bool value);
}

const int _maxQueryLength = 200;

/// Ghi lại tín hiệu của người dùng quanh địa điểm và tìm kiếm. Mọi thứ ghi vào hàng đợi trên máy trước,
/// rồi được gửi gộp sau [flushDelay] kể từ lần ghi cuối, nên không chặn giao diện và dùng được khi ngoại tuyến.
class PlaceEventLogger {
  PlaceEventLogger({
    required PlaceEventStore store,
    required PlaceEventSettings settings,
    required Future<void> Function() flush,
    DateTime Function()? clock,
    String Function()? newId,
    this.flushDelay = const Duration(seconds: 5),
    this.impressionCooldown = const Duration(minutes: 10),
  })  : _store = store,
        _settings = settings,
        _flush = flush,
        _clock = clock ?? DateTime.now,
        _newId = newId ?? (() => const Uuid().v4());

  final PlaceEventStore _store;
  final PlaceEventSettings _settings;
  final Future<void> Function() _flush;
  final DateTime Function() _clock;
  final String Function() _newId;
  final Duration flushDelay;

  /// Một địa điểm hiện lại trong danh sách nhiều lần chỉ tính một lượt xem trong khoảng này.
  final Duration impressionCooldown;

  final Map<String, DateTime> _lastImpression = <String, DateTime>{};
  Timer? _timer;

  Future<void> log(String placeId, PlaceEventType type) async {
    final DateTime now = _clock();
    if (type == PlaceEventType.impression) {
      final DateTime? last = _lastImpression[placeId];
      if (last != null && now.difference(last) < impressionCooldown) return;
      _lastImpression[placeId] = now;
    }
    await _store.addEvent(PlaceEvent(
      id: _newId(),
      placeId: placeId,
      type: type,
      occurredAt: now.toUtc(),
      timeSlot: timeSlotName(now.hour),
    ));
    _schedule();
  }

  /// Ghi một lần tìm kiếm. Không làm gì nếu người dùng đã tắt việc lưu nội dung câu tìm.
  Future<void> logSearch({
    required String query,
    required int resultCount,
    Map<String, Object?>? intent,
    String? clickedPlaceId,
  }) async {
    if (!_settings.uploadSearchText) return;
    String q = query.split(RegExp(r'\s+')).where((String s) => s.isNotEmpty).join(' ');
    if (q.isEmpty) return;
    if (q.length > _maxQueryLength) q = q.substring(0, _maxQueryLength);
    await _store.addSearch(PlaceSearchEvent(
      id: _newId(),
      query: q,
      resultCount: resultCount < 0 ? 0 : resultCount,
      occurredAt: _clock().toUtc(),
      intent: intent,
      clickedPlaceId: clickedPlaceId,
    ));
    _schedule();
  }

  /// Gửi ngay (ví dụ sau khi đăng nhập hoặc khi mở ứng dụng).
  Future<void> flushNow() {
    _timer?.cancel();
    return _flush();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(flushDelay, () => unawaited(_flush()));
  }

  void dispose() => _timer?.cancel();
}
