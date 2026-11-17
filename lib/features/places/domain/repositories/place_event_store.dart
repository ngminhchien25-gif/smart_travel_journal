import '../entities/place_event.dart';

/// Hàng đợi sự kiện chờ gửi lên máy chủ. Sắp theo thời gian xảy ra, cũ trước.
abstract interface class PlaceEventStore {
  Future<void> addEvent(PlaceEvent event);

  Future<List<PlaceEvent>> pendingEvents(int limit);

  Future<void> removeEvents(Iterable<String> ids);

  Future<void> addSearch(PlaceSearchEvent event);

  Future<List<PlaceSearchEvent>> pendingSearches(int limit);

  Future<void> removeSearches(Iterable<String> ids);

  /// Xóa mọi thứ đang chờ gửi (dùng khi người dùng xóa lịch sử).
  Future<void> clear();
}
