import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/sync/domain/entities/sync_models.dart';
import 'package:smart_travel_journal/features/sync/presentation/cubit/sync_cubit.dart';

import 'sync_cubit_test.dart'
    show FakeConnectivity, FakeLocalData, FakeMeta, FakeRunSync;

void main() {
  late FakeRunSync run;
  late FakeConnectivity net;
  late SyncCubit cubit;

  setUp(() {
    run = FakeRunSync();
    net = FakeConnectivity();
    cubit = SyncCubit(
      runSync: run,
      localData: FakeLocalData(),
      meta: FakeMeta(),
      connectivity: net,
      debounce: const Duration(milliseconds: 20),
      backoff: (int _) => const Duration(milliseconds: 20),
    );
  });

  tearDown(() async {
    await cubit.close();
    await net.controller.close();
  });

  test('chỉ đẩy lên (không kéo gì): dataRevision tăng để nạp lại cờ "đã đồng bộ"', () async {
    run.queue.add(const Right<Failure, SyncResult>(
        SyncResult(pushed: 1, stale: 0, pulled: 0)));

    cubit.setSignedIn(true);
    await pumpEventQueue();

    expect(cubit.state.dataRevision, 1);
  });

  test('không đẩy, không kéo: dataRevision giữ nguyên (không nạp lại vô ích)', () async {
    cubit.setSignedIn(true);
    await pumpEventQueue();

    expect(cubit.state.dataRevision, 0);
  });
}