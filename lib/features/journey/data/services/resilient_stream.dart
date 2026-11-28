import 'dart:async';
import 'dart:math' as math;

class _End {
  const _End(this.error, this.stackTrace);

  final Object? error;
  final StackTrace? stackTrace;
}

/// Mở lại một luồng khi nó lỗi hoặc đóng bất ngờ (ví dụ nhà cung cấp vị trí bị hệ thống ngắt tạm thời),
/// thay vì để việc ghi hành trình chết lặng lẽ.
///
/// - [open] nhận số lần đã thất bại liên tiếp (0 ở lần mở đầu) để người gọi đổi cách mở (ví dụ chuyển nhà cung cấp).
/// - Lỗi mà [isFatal] trả true (hết quyền, tắt dịch vụ vị trí) được ném ra ngay, không thử lại.
/// - Nhận được một giá trị thì đếm thất bại về 0. Thất bại liên tiếp quá [maxAttempts] lần thì ném lỗi cuối.
/// - Giữa các lần thử chờ [backoff] (mặc định 2, 4, 8, 16, 30 giây).
/// - Hủy đăng ký luồng này thì dừng NGAY (hủy luôn luồng bên trong), kể cả khi đang chờ giá trị tiếp theo.
Stream<T> resilientStream<T>({
  required Stream<T> Function(int failures) open,
  bool Function(Object error)? isFatal,
  int maxAttempts = 5,
  Duration Function(int failures)? backoff,
  Future<void> Function(Duration)? delay,
}) {
  final Future<void> Function(Duration) wait = delay ?? Future<void>.delayed;
  StreamSubscription<T>? inner;
  Completer<_End>? current;
  bool cancelled = false;
  late final StreamController<T> controller;

  Future<void> run() async {
    int failures = 0;
    while (!cancelled) {
      final Completer<_End> ended = Completer<_End>();
      current = ended;
      try {
        inner = open(failures).listen(
          (T value) {
            failures = 0;
            if (!cancelled) controller.add(value);
          },
          onError: (Object e, StackTrace st) {
            if (!ended.isCompleted) ended.complete(_End(e, st));
          },
          onDone: () {
            if (!ended.isCompleted) ended.complete(const _End(null, null));
          },
          cancelOnError: true,
        );
      } catch (e, st) {
        if (!ended.isCompleted) ended.complete(_End(e, st));
      }

      final _End end = await ended.future;
      inner = null;
      if (cancelled) return;

      final Object? error = end.error;
      if (error != null && (isFatal?.call(error) ?? false)) {
        controller.addError(error, end.stackTrace);
        await controller.close();
        return;
      }
      failures++;
      if (failures > maxAttempts) {
        controller.addError(
          error ?? StateError('Luồng bị đóng bất ngờ nhiều lần liên tiếp'),
          end.stackTrace,
        );
        await controller.close();
        return;
      }
      await wait(backoff?.call(failures) ?? Duration(seconds: math.min(30, 1 << failures)));
    }
  }

  controller = StreamController<T>(
    onListen: () => unawaited(run()),
    onCancel: () async {
      cancelled = true;
      final StreamSubscription<T>? s = inner;
      inner = null;
      final Completer<_End>? c = current;
      if (c != null && !c.isCompleted) c.complete(const _End(null, null));
      await s?.cancel();
    },
  );
  return controller.stream;
}
