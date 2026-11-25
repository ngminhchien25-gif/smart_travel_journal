import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/place_photo.dart';

class PlacePhotosState extends Equatable {
  const PlacePhotosState({
    this.resolved = const <String, PlacePhoto?>{},
    this.enabled = true,
  });

  /// Khóa có mặt nghĩa là đã biết kết quả; giá trị null nghĩa là không có ảnh.
  final Map<String, PlacePhoto?> resolved;
  final bool enabled;

  PlacePhotosState copyWith({
    Map<String, PlacePhoto?>? resolved,
    bool? enabled,
  }) => PlacePhotosState(
    resolved: resolved ?? this.resolved,
    enabled: enabled ?? this.enabled,
  );

  @override
  List<Object?> get props => <Object?>[resolved, enabled];
}

/// Bộ nhớ ảnh địa điểm dùng chung cho cả ứng dụng. Máy chủ chờ ngắn để tìm ảnh rồi mới trả lời; chưa xong thì báo
/// "đang chờ" và ở đây hỏi lại vài lần, lần thứ k chờ `retryDelay * k` (mặc định 1,5 / 3 / 4,5 giây). Hết lượt mà
/// vẫn chưa có thì bỏ, lần mở sau hỏi tiếp.
///
/// [prefetch] tải trước ảnh đã có sẵn trên máy chủ cho các địa điểm quanh người dùng (không kích hoạt tìm ảnh).
class PlacePhotosCubit extends Cubit<PlacePhotosState> {
  PlacePhotosCubit({
    required PlacePhotoSource source,
    PlacePhotoCacheSource? cacheSource,
    this.batchSize = 12,
    this.maxAttempts = 4,
    this.retryDelay = const Duration(milliseconds: 1500),
    Future<void> Function(Duration)? delay,
  }) : _source = source,
       _cacheSource = cacheSource,
       _delay = delay ?? _defaultDelay,
       super(const PlacePhotosState());

  static Future<void> _defaultDelay(Duration d) => Future<void>.delayed(d);

  final PlacePhotoSource _source;
  final PlacePhotoCacheSource? _cacheSource;
  final Future<void> Function(Duration) _delay;
  final int batchSize;
  final int maxAttempts;
  final Duration retryDelay;

  final Set<String> _inFlight = <String>{};

  /// Xin ảnh cho các địa điểm chưa biết kết quả. Hoàn tất khi đã xử lý xong, kể cả các lần hỏi lại.
  Future<void> request(Iterable<String> ids) async {
    final List<String> want = <String>[
      for (final String id in ids.toSet())
        if (!state.resolved.containsKey(id) && !_inFlight.contains(id)) id,
    ];
    if (want.isEmpty || !state.enabled) return;
    for (int i = 0; i < want.length; i += batchSize) {
      final List<String> batch = want.sublist(
        i,
        i + batchSize > want.length ? want.length : i + batchSize,
      );
      await _fetchWithRetries(batch);
    }
  }

  /// Tải trước ảnh ĐÃ CÓ trên máy chủ cho các địa điểm chưa biết kết quả. Chỉ đọc bộ nhớ đệm của máy chủ (không làm
  /// máy chủ gọi Wikimedia), không hỏi lại, bỏ qua mọi lỗi. Địa điểm máy chủ chưa kiểm tra vắng mặt trong câu trả lời
  /// nên vẫn "chưa biết" và sẽ được [request] xin khi người dùng mở nó.
  Future<void> prefetch(Iterable<String> ids) async {
    final PlacePhotoCacheSource? cache = _cacheSource;
    if (cache == null || isClosed) return;
    final List<String> want = <String>[
      for (final String id in ids.toSet())
        if (!state.resolved.containsKey(id)) id,
    ];
    for (int i = 0; i < want.length; i += batchSize) {
      if (isClosed) return;
      final List<String> batch = want.sublist(
        i,
        i + batchSize > want.length ? want.length : i + batchSize,
      );
      final PlacePhotosResult? r = await _fetchCachedOrNull(cache, batch);
      if (r == null || isClosed) continue;
      final Map<String, PlacePhoto?> next = Map<String, PlacePhoto?>.of(
        state.resolved,
      );
      bool changed = false;
      for (final MapEntry<String, PlacePhoto?> e in r.photos.entries) {
        if (next.containsKey(e.key))
          continue; // không đè kết quả mới hơn do request() vừa lấy
        next[e.key] = e.value;
        changed = true;
      }
      if (changed) emit(state.copyWith(resolved: next));
    }
  }

  Future<PlacePhotosResult?> _fetchCachedOrNull(
    PlacePhotoCacheSource cache,
    List<String> batch,
  ) async {
    try {
      return (await cache.fetchCached(batch))
          .fold<PlacePhotosResult?>((_) => null, (PlacePhotosResult v) => v);
    } on Object {
      return null; // tải trước chỉ là phần phụ
    }
  }

  Future<void> _fetchWithRetries(List<String> batch) async {
    _inFlight.addAll(batch);
    try {
      List<String> todo = batch;
      for (
        int attempt = 1;
        attempt <= maxAttempts && todo.isNotEmpty;
        attempt++
      ) {
        if (isClosed) return;
        final result = await _source.fetch(todo);
        if (isClosed) return;
        final PlacePhotosResult? r = result.fold<PlacePhotosResult?>(
          (_) => null,
          (PlacePhotosResult v) => v,
        );
        if (r == null) return; // lỗi mạng: để lần xin sau thử lại
        final Map<String, PlacePhoto?> next = Map<String, PlacePhoto?>.of(
          state.resolved,
        );
        for (final MapEntry<String, PlacePhoto?> e in r.photos.entries) {
          if (!r.pending.contains(e.key)) next[e.key] = e.value;
        }
        emit(state.copyWith(resolved: next, enabled: r.enabled));
        if (!r.enabled) return;
        todo = <String>[
          for (final String id in r.pending)
            if (!next.containsKey(id)) id,
        ];
        if (todo.isNotEmpty && attempt < maxAttempts) {
          await _delay(retryDelay * attempt);
        }
      }
    } finally {
      _inFlight.removeAll(batch);
    }
  }
}
