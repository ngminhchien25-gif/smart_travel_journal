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

  PlacePhotosState copyWith({Map<String, PlacePhoto?>? resolved, bool? enabled}) =>
      PlacePhotosState(
        resolved: resolved ?? this.resolved,
        enabled: enabled ?? this.enabled,
      );

  @override
  List<Object?> get props => <Object?>[resolved, enabled];
}

/// Bộ nhớ ảnh địa điểm dùng chung cho cả ứng dụng. Máy chủ chưa có ảnh thì tìm ở nền và báo "đang chờ";
/// ở đây hỏi lại vài lần cách nhau [retryDelay], hết lượt mà vẫn chưa có thì bỏ, lần mở sau hỏi tiếp.
class PlacePhotosCubit extends Cubit<PlacePhotosState> {
  PlacePhotosCubit({
    required PlacePhotoSource source,
    this.batchSize = 12,
    this.maxAttempts = 3,
    this.retryDelay = const Duration(seconds: 4),
  })  : _source = source,
        super(const PlacePhotosState());

  final PlacePhotoSource _source;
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

  Future<void> _fetchWithRetries(List<String> batch) async {
    _inFlight.addAll(batch);
    try {
      List<String> todo = batch;
      for (int attempt = 1; attempt <= maxAttempts && todo.isNotEmpty; attempt++) {
        if (isClosed) return;
        final result = await _source.fetch(todo);
        if (isClosed) return;
        final PlacePhotosResult? r = result.fold<PlacePhotosResult?>(
          (_) => null,
          (PlacePhotosResult v) => v,
        );
        if (r == null) return; // lỗi mạng: để lần xin sau thử lại
        final Map<String, PlacePhoto?> next = Map<String, PlacePhoto?>.of(state.resolved);
        for (final MapEntry<String, PlacePhoto?> e in r.photos.entries) {
          if (!r.pending.contains(e.key)) next[e.key] = e.value;
        }
        emit(state.copyWith(resolved: next, enabled: r.enabled));
        if (!r.enabled) return;
        todo = <String>[for (final String id in r.pending) if (!next.containsKey(id)) id];
        if (todo.isNotEmpty && attempt < maxAttempts) {
          await Future<void>.delayed(retryDelay);
        }
      }
    } finally {
      _inFlight.removeAll(batch);
    }
  }
}
