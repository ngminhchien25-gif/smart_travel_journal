import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/sync/presentation/cubit/sync_cubit.dart';

import 'sync_cubit_test.dart'
    show FakeConnectivity, FakeLocalData, FakeMeta, FakeRunSync;

void main() {
  late FakeRunSync run;
  late FakeLocalData local;
  late FakeMeta meta;
  late FakeConnectivity net;
  late SyncCubit cubit;

  SyncCubit build({Future<bool> Function()? hasSession}) => SyncCubit(
        runSync: run,
        localData: local,
        meta: meta,
        connectivity: net,
        debounce: const Duration(milliseconds: 20),
        backoff: (int _) => const Duration(milliseconds: 20),
        clock: () => DateTime.utc(2026, 10, 14, 2),
        hasSession: hasSession,
      );

  setUp(() {
    run = FakeRunSync();
    local = FakeLocalData();
    meta = FakeMeta();
    net = FakeConnectivity();
  });

  tearDown(() async {
    await cubit.close();
    await net.controller.close();
  });

  test('sự kiện đăng nhập bị lỡ: syncNow tự phát hiện phiên và vẫn đồng bộ', () async {
    cubit = build(hasSession: () async => true);

    await cubit.syncNow();

    expect(run.calls, 1);
  });

  test('requestSync khi chưa được báo nhưng đã có phiên: tự bật rồi đồng bộ', () async {
    cubit = build(hasSession: () async => true);

    cubit.requestSync();
    await Future<void>.delayed(const Duration(milliseconds: 120));

    expect(run.calls, 1);
  });

  test('start(): đã có phiên lưu sẵn thì tự đồng bộ, không cần ai gọi setSignedIn', () async {
    cubit = build(hasSession: () async => true);

    await cubit.start();
    await pumpEventQueue();

    expect(run.calls, 1);
  });

  test('không có phiên: syncNow không chạy', () async {
    cubit = build(hasSession: () async => false);

    await cubit.syncNow();

    expect(run.calls, 0);
  });

  test('sau pause: không tự bật lại dù token chưa bị xóa', () async {
    cubit = build(hasSession: () async => true);
    cubit.setSignedIn(true);
    await pumpEventQueue();
    expect(run.calls, 1);

    await cubit.pause();
    await cubit.syncNow();

    expect(run.calls, 1);
  });

  test('đăng nhập lại sau pause: đồng bộ trở lại', () async {
    cubit = build(hasSession: () async => true);
    cubit.setSignedIn(true);
    await pumpEventQueue();
    await cubit.pause();

    cubit.setSignedIn(true);
    await pumpEventQueue();

    expect(run.calls, 2);
  });

  test('đăng xuất xong (setSignedIn(false)) và token đã mất: không tự bật lại', () async {
    bool hasToken = true;
    cubit = build(hasSession: () async => hasToken);
    cubit.setSignedIn(true);
    await pumpEventQueue();

    hasToken = false;
    cubit.setSignedIn(false);
    await cubit.syncNow();

    expect(run.calls, 1);
  });
}