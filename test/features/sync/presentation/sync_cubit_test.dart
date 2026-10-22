import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/core/network/connectivity_watcher.dart';
import 'package:smart_travel_journal/features/auth/domain/local_user_data.dart';
import 'package:smart_travel_journal/features/sync/domain/entities/sync_models.dart';
import 'package:smart_travel_journal/features/sync/domain/sync_ports.dart';
import 'package:smart_travel_journal/features/sync/domain/usecases/run_sync.dart';
import 'package:smart_travel_journal/features/sync/presentation/cubit/sync_cubit.dart';
import 'package:smart_travel_journal/features/sync/presentation/cubit/sync_state.dart';

class FakeRunSync extends Fake implements RunSync {
  final List<Either<Failure, SyncResult>> queue = <Either<Failure, SyncResult>>[];
  Either<Failure, SyncResult> fallback =
      const Right<Failure, SyncResult>(SyncResult(pushed: 0, stale: 0, pulled: 0));
  Completer<void>? gate;
  int calls = 0;

  @override
  Future<Either<Failure, SyncResult>> call(NoSyncParams params) async {
    calls++;
    await gate?.future;
    return queue.isNotEmpty ? queue.removeAt(0) : fallback;
  }
}

class FakeLocalData extends Fake implements LocalUserData {
  int unsynced = 0;

  @override
  Future<int> unsyncedCount() async => unsynced;
}

class FakeMeta extends Fake implements SyncMeta {
  DateTime? last;

  @override
  DateTime? lastSync() => last;
}

class FakeConnectivity implements ConnectivityWatcher {
  FakeConnectivity({this.online = true});

  bool online;
  final StreamController<bool> controller = StreamController<bool>.broadcast();

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get onlineChanges => controller.stream;
}

void main() {
  late FakeRunSync run;
  late FakeLocalData local;
  late FakeMeta meta;
  late FakeConnectivity net;
  late SyncCubit cubit;

  SyncCubit build({Duration debounce = const Duration(milliseconds: 20)}) =>
      SyncCubit(
        runSync: run,
        localData: local,
        meta: meta,
        connectivity: net,
        debounce: debounce,
        clock: () => DateTime.utc(2026, 10, 14, 2),
        backoff: (int _) => const Duration(milliseconds: 20),
      );

  setUp(() {
    run = FakeRunSync();
    local = FakeLocalData();
    meta = FakeMeta()..last = DateTime.utc(2026, 10, 14, 1);
    net = FakeConnectivity();
    cubit = build();
  });

  tearDown(() async {
    await cubit.close();
    await net.controller.close();
  });

  test('chưa đăng nhập: syncNow không làm gì', () async {
    await cubit.start();
    await cubit.syncNow();
    expect(run.calls, 0);
    expect(cubit.state.status, SyncStatus.idle);
  });

  test('đăng nhập: đồng bộ ngay, cập nhật lastSyncedAt', () async {
    await cubit.start();
    cubit.setSignedIn(true);
    await pumpEventQueue();

    expect(run.calls, 1);
    expect(cubit.state.status, SyncStatus.success);
    expect(cubit.state.lastSyncedAt, DateTime.utc(2026, 10, 14, 2));
  });

  test('kéo được dữ liệu mới: dataRevision tăng; không có gì mới: giữ nguyên', () async {
    await cubit.start();
    run.queue.add(const Right<Failure, SyncResult>(
        SyncResult(pushed: 0, stale: 0, pulled: 2)));
    cubit.setSignedIn(true);
    await pumpEventQueue();
    expect(cubit.state.dataRevision, 1);

    await cubit.syncNow(); 
    expect(cubit.state.dataRevision, 1);
  });

  test('máy chủ thắng xung đột (stale > 0) cũng tăng dataRevision', () async {
    await cubit.start();
    run.queue.add(const Right<Failure, SyncResult>(
        SyncResult(pushed: 0, stale: 1, pulled: 0)));
    cubit.setSignedIn(true);
    await pumpEventQueue();
    expect(cubit.state.dataRevision, 1);
  });

  test('ngoại tuyến: không gọi đồng bộ, chỉ cập nhật số chờ', () async {
    net.online = false;
    local.unsynced = 3;
    await cubit.start();
    cubit.setSignedIn(true);
    await pumpEventQueue();

    expect(run.calls, 0);
    expect(cubit.state.pendingCount, 3);
  });

  test('có mạng trở lại: thử đồng bộ ngay', () async {
    net.online = false;
    await cubit.start();
    cubit.setSignedIn(true);
    await pumpEventQueue();
    expect(run.calls, 0);

    net.online = true;
    net.controller.add(true);
    await pumpEventQueue();
    expect(run.calls, 1);
  });

  test('lỗi: báo failure rồi tự thử lại theo backoff', () async {
    await cubit.start();
    local.unsynced = 2;
    run.queue.add(const Left<Failure, SyncResult>(ServerFailure('Máy chủ lỗi')));

    cubit.setSignedIn(true);
    await pumpEventQueue();
    expect(cubit.state.status, SyncStatus.failure);
    expect(cubit.state.errorMessage, 'Máy chủ lỗi');
    expect(cubit.state.pendingCount, 2);

    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(run.calls, 2);
    expect(cubit.state.status, SyncStatus.success);
    expect(cubit.state.errorMessage, isNull);
  });

  test('single-flight: yêu cầu lúc đang chạy chỉ thêm đúng một lượt sau đó', () async {
    await cubit.start();
    run.gate = Completer<void>();
    cubit.setSignedIn(true);
    await pumpEventQueue();
    expect(run.calls, 1);

    unawaited(cubit.syncNow());
    unawaited(cubit.syncNow());
    unawaited(cubit.syncNow());
    await pumpEventQueue();
    expect(run.calls, 1);

    run.gate!.complete();
    await pumpEventQueue();
    expect(run.calls, 2);
  });

  test('requestSync gom nhiều lần gọi liên tiếp thành một lượt', () async {
    await cubit.start();
    cubit.setSignedIn(true);
    await pumpEventQueue();
    final int before = run.calls;

    cubit.requestSync();
    cubit.requestSync();
    cubit.requestSync();
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(run.calls, before + 1);
  });

  test('pause chờ lượt đang chạy xong rồi mới trả về', () async {
    await cubit.start();
    run.gate = Completer<void>();
    cubit.setSignedIn(true);
    await pumpEventQueue();

    bool paused = false;
    final Future<void> p = cubit.pause().then((_) => paused = true);
    await pumpEventQueue();
    expect(paused, isFalse);

    run.gate!.complete();
    await p;
    expect(paused, isTrue);
  });

  test('sau pause: kết quả lượt cũ bị bỏ, không hẹn thử lại', () async {
    await cubit.start();
    run.gate = Completer<void>();
    run.queue.add(const Left<Failure, SyncResult>(ServerFailure('Lỗi')));
    cubit.setSignedIn(true);
    await pumpEventQueue();

    final Future<void> p = cubit.pause();
    run.gate!.complete();
    await p;

    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(run.calls, 1);
  });

  test('đăng xuất: đưa trạng thái về ban đầu', () async {
    await cubit.start();
    cubit.setSignedIn(true);
    await pumpEventQueue();
    expect(cubit.state.status, SyncStatus.success);

    cubit.setSignedIn(false);
    expect(cubit.state, const SyncState());
  });
}