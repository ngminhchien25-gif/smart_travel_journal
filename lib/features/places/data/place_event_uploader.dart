import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../core/error/failures.dart';
import 'places_dio_error.dart';
import '../domain/entities/place_event.dart';
import '../domain/repositories/place_event_store.dart';

class UploadReport extends Equatable {
  const UploadReport({this.events = 0, this.searches = 0, this.dropped = 0});

  /// Số sự kiện và lần tìm đã gửi xong.
  final int events;
  final int searches;

  /// Số mục bị máy chủ từ chối vì sai định dạng (không gửi lại được nên bị bỏ).
  final int dropped;

  @override
  List<Object?> get props => <Object?>[events, searches, dropped];
}

class _Tally {
  int events = 0;
  int searches = 0;
  int dropped = 0;

  UploadReport get report =>
      UploadReport(events: events, searches: searches, dropped: dropped);
}

/// Gửi hàng đợi sự kiện lên máy chủ (cần đăng nhập). Lỗi mạng hoặc 401 thì giữ nguyên hàng đợi để gửi lại sau.
class PlaceEventUploader {
  PlaceEventUploader({
    required Dio dio,
    required PlaceEventStore store,
    this.batchSize = 100,
    this.maxSearchesPerFlush = 50,
    this.onCleared,
  })  : _dio = dio,
        _store = store;

  final Dio _dio;
  final PlaceEventStore _store;
  final int batchSize;
  final int maxSearchesPerFlush;

  /// Gọi khi người dùng xóa lịch sử (sau khi hàng đợi trên máy đã xóa): nơi để xóa luôn lịch sử cá nhân hóa trên máy.
  /// Lỗi trong hàm này bị bỏ qua. Có thể gán sau khi tạo.
  Future<void> Function()? onCleared;

  bool _flushing = false;

  /// 400 và 422: máy chủ từ chối chính nội dung, gửi lại cũng vô ích.
  static bool _isRejected(DioException e) {
    final int? code = e.response?.statusCode;
    return code == 400 || code == 422;
  }

  Future<void> _postEvents(List<PlaceEvent> batch) => _dio.post<Object?>(
        '/places/events',
        data: <String, Object?>{
          'events': <Map<String, Object?>>[for (final PlaceEvent e in batch) e.toJson()],
        },
      );

  Future<void> _postSearch(PlaceSearchEvent event) =>
      _dio.post<Object?>('/places/search-events', data: event.toJson());

  Future<Either<Failure, UploadReport>> flush() async {
    if (_flushing) return const Right<Failure, UploadReport>(UploadReport());
    _flushing = true;
    final _Tally tally = _Tally();
    try {
      while (true) {
        final List<PlaceEvent> batch = await _store.pendingEvents(batchSize);
        if (batch.isEmpty) break;
        try {
          await _postEvents(batch);
          await _store.removeEvents(<String>[for (final PlaceEvent e in batch) e.id]);
          tally.events += batch.length;
        } on DioException catch (e) {
          if (!_isRejected(e)) return Left<Failure, UploadReport>(mapPlacesDioError(e));
          // Cả lô bị từ chối: gửi từng sự kiện để tách riêng sự kiện hỏng, đừng làm mất các sự kiện tốt.
          for (final PlaceEvent one in batch) {
            try {
              await _postEvents(<PlaceEvent>[one]);
              await _store.removeEvents(<String>[one.id]);
              tally.events++;
            } on DioException catch (inner) {
              if (!_isRejected(inner)) {
                return Left<Failure, UploadReport>(mapPlacesDioError(inner));
              }
              await _store.removeEvents(<String>[one.id]);
              tally.dropped++;
            }
          }
        }
      }

      final List<PlaceSearchEvent> searches =
          await _store.pendingSearches(maxSearchesPerFlush);
      for (final PlaceSearchEvent s in searches) {
        try {
          await _postSearch(s);
          await _store.removeSearches(<String>[s.id]);
          tally.searches++;
        } on DioException catch (e) {
          if (!_isRejected(e)) return Left<Failure, UploadReport>(mapPlacesDioError(e));
          await _store.removeSearches(<String>[s.id]);
          tally.dropped++;
        }
      }
      return Right<Failure, UploadReport>(tally.report);
    } finally {
      _flushing = false;
    }
  }

  /// Xóa lịch sử của người dùng: hàng đợi trên máy và toàn bộ dữ liệu trên máy chủ.
  /// Hàng đợi trên máy luôn được xóa trước; nếu máy chủ không với tới được thì báo lỗi để người dùng thử lại.
  Future<Either<Failure, Unit>> clearHistory() async {
    await _store.clear();
    try {
      await onCleared?.call();
    } on Object {
      // xóa lịch sử trên máy hỏng thì vẫn tiếp tục xóa trên máy chủ
    }
    try {
      await _dio.delete<Object?>('/places/history');
      return const Right<Failure, Unit>(unit);
    } on DioException catch (e) {
      return Left<Failure, Unit>(mapPlacesDioError(e));
    }
  }
}
