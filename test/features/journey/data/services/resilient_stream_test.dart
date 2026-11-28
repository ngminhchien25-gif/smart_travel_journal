import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/journey/data/services/resilient_stream.dart';

class _Fatal implements Exception {}

void main() {
  final List<Duration> waits = <Duration>[];
  Future<void> noWait(Duration d) async => waits.add(d);

  setUp(waits.clear);

  test('luồng bình thường: chuyển nguyên giá trị, mở đúng một lần', () async {
    int opened = 0;
    final Stream<int> s = resilientStream<int>(
      open: (int f) {
        opened++;
        return Stream<int>.fromIterable(<int>[1, 2, 3]);
      },
      maxAttempts: 0,
      delay: noWait,
    );

    // luồng đóng ngay sau 3 giá trị nên sẽ vượt giới hạn thử lại 0 và ném lỗi sau khi đã chuyển đủ giá trị
    final List<int> got = <int>[];
    await expectLater(s.forEach(got.add), throwsA(isA<StateError>()));
    expect(got, <int>[1, 2, 3]);
    expect(opened, 1);
  });

  test('lỗi giữa chừng thì mở lại và tiếp tục nhận giá trị, đếm số lần thất bại', () async {
    final List<int> attempts = <int>[];
    final Stream<int> s = resilientStream<int>(
      open: (int f) {
        attempts.add(f);
        if (f == 0) return Stream<int>.fromFutures(<Future<int>>[Future<int>.value(1), Future<int>.error(StateError('mất'))]);
        return Stream<int>.fromIterable(<int>[2, 3]);
      },
      delay: noWait,
    );

    final List<int> got = await s.take(3).toList();

    expect(got, <int>[1, 2, 3]);
    // lần mở thứ hai chạy sau 1 lần thất bại; có giá trị 1 ở lần đầu nên đếm đã về 0 rồi tăng lên 1
    expect(attempts, <int>[0, 1]);
  });

  test('nhận được giá trị thì đếm thất bại về 0 (không bị cộng dồn qua nhiều lần mất kết nối)', () async {
    int opened = 0;
    final List<int> attempts = <int>[];
    final Stream<int> s = resilientStream<int>(
      open: (int f) {
        attempts.add(f);
        opened++;
        return Stream<int>.fromFutures(<Future<int>>[Future<int>.value(opened), Future<int>.error(StateError('mất'))]);
      },
      maxAttempts: 2,
      delay: noWait,
    );

    final List<int> got = await s.take(6).toList();

    expect(got, <int>[1, 2, 3, 4, 5, 6]);
    expect(attempts.every((int f) => f <= 1), isTrue);
  });

  test('thất bại liên tiếp quá giới hạn thì ném lỗi cuối', () async {
    int opened = 0;
    final Stream<int> s = resilientStream<int>(
      open: (int f) {
        opened++;
        return Stream<int>.error(StateError('hỏng $opened'));
      },
      maxAttempts: 3,
      delay: noWait,
    );

    await expectLater(s.toList(), throwsA(isA<StateError>().having((StateError e) => e.message, 'message', 'hỏng 4')));
    expect(opened, 4);
  });

  test('lỗi nghiêm trọng (isFatal) ném ngay, không thử lại', () async {
    int opened = 0;
    final Stream<int> s = resilientStream<int>(
      open: (int f) {
        opened++;
        return Stream<int>.error(_Fatal());
      },
      isFatal: (Object e) => e is _Fatal,
      delay: noWait,
    );

    await expectLater(s.toList(), throwsA(isA<_Fatal>()));
    expect(opened, 1);
    expect(waits, isEmpty);
  });

  test('luồng đóng bất ngờ cũng được mở lại', () async {
    int opened = 0;
    final Stream<int> s = resilientStream<int>(
      open: (int f) {
        opened++;
        return opened == 1 ? Stream<int>.fromIterable(<int>[1]) : Stream<int>.fromIterable(<int>[2]);
      },
      delay: noWait,
    );

    expect(await s.take(2).toList(), <int>[1, 2]);
    expect(opened, 2);
  });

  test('chờ tăng dần giữa các lần thử: 2, 4, 8 giây', () async {
    final Stream<int> s = resilientStream<int>(
      open: (int f) => Stream<int>.error(StateError('hỏng')),
      maxAttempts: 3,
      delay: noWait,
    );

    await expectLater(s.toList(), throwsA(isA<StateError>()));

    expect(waits, <Duration>[const Duration(seconds: 2), const Duration(seconds: 4), const Duration(seconds: 8)]);
  });

  test('hủy đăng ký thì dừng hẳn, không mở lại nữa', () async {
    int opened = 0;
    final StreamController<int> source = StreamController<int>();
    final Stream<int> s = resilientStream<int>(
      open: (int f) {
        opened++;
        return source.stream;
      },
      delay: noWait,
    );
    final List<int> got = <int>[];
    final StreamSubscription<int> sub = s.listen(got.add);

    source.add(1);
    await pumpEventQueue();
    await sub.cancel();
    await source.close();
    await pumpEventQueue();

    expect(got, <int>[1]);
    expect(opened, 1);
  });
}
