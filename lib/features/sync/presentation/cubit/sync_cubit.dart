import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/connectivity_watcher.dart';
import '../../../auth/domain/local_user_data.dart';
import '../../domain/entities/sync_models.dart';
import '../../domain/sync_backoff.dart';
import '../../domain/sync_ports.dart';
import '../../domain/usecases/run_sync.dart';
import 'sync_state.dart';

class SyncCubit extends Cubit<SyncState> {
  SyncCubit({
    required RunSync runSync,
    required LocalUserData localData,
    required SyncMeta meta,
    required ConnectivityWatcher connectivity,
    this.debounce = const Duration(seconds: 2),
    Duration Function(int failures) backoff = syncBackoff,
  })  : _runSync = runSync,
        _localData = localData,
        _meta = meta,
        _connectivity = connectivity,
        _backoff = backoff,
        super(const SyncState());

  final Duration debounce;

  final RunSync _runSync;
  final LocalUserData _localData;
  final SyncMeta _meta;
  final ConnectivityWatcher _connectivity;
  final Duration Function(int failures) _backoff;

  Timer? _debounceTimer;
  Timer? _retryTimer;
  StreamSubscription<bool>? _connectivitySub;
  Future<void>? _inFlight;
  bool _signedIn = false;
  bool _online = true;
  bool _rerun = false;
  int _failures = 0;

  Future<void> start() async {
    _online = await _connectivity.isOnline;
    if (isClosed) return;
    await _connectivitySub?.cancel();
    _connectivitySub = _connectivity.onlineChanges.listen(_onConnectivity);
    emit(state.copyWith(lastSyncedAt: _meta.lastSync()));
  }

  void _onConnectivity(bool online) {
    final bool regained = online && !_online;
    _online = online;
    if (regained && _signedIn) syncNow();
  }

  void setSignedIn(bool signedIn) {
    if (signedIn && _signedIn) return;
    _signedIn = signedIn;
    _cancelTimers();
    _failures = 0;
    if (signedIn) {
      syncNow();
    } else {
      emit(const SyncState());
    }
  }

  Future<void> pause() async {
    _signedIn = false;
    _cancelTimers();
    final Future<void>? running = _inFlight;
    if (running != null) await running;
  }

  void requestSync() {
    if (!_signedIn) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, syncNow);
  }

  Future<void> refreshPending() async {
    final int n = await _localData.unsyncedCount();
    if (!isClosed && n != state.pendingCount) emit(state.copyWith(pendingCount: n));
  }

  Future<void> syncNow() async {
  if (!_signedIn) return;
  _debounceTimer?.cancel();
  _retryTimer?.cancel();
  _online = await _connectivity.isOnline;
  if (isClosed || !_signedIn) return;
  if (!_online) return refreshPending();

  final Future<void>? running = _inFlight;
  if (running != null) {
    _rerun = true;
    return running;
  }
  return _inFlight = _loop();
}

  Future<void> _loop() async {
    try {
      do {
        _rerun = false;
        emit(state.copyWith(status: SyncStatus.syncing, clearError: true));

        final Either<Failure, SyncResult> result =
            await _runSync(const NoSyncParams());
        final int pending = await _localData.unsyncedCount();
        if (isClosed || !_signedIn) return;

        result.fold(
          (Failure f) {
            _failures++;
            final Duration wait = _backoff(_failures);
            if (kDebugMode) {
              debugPrint('[sync] lỗi: ${f.message}; thử lại sau ${wait.inSeconds}s');
            }
            emit(state.copyWith(
              status: SyncStatus.failure,
              errorMessage: f.message,
              pendingCount: pending,
            ));
            _retryTimer = Timer(wait, syncNow);
          },
          (SyncResult r) {
            _failures = 0;
            if (kDebugMode) {
              debugPrint('[sync] xong: đẩy ${r.pushed}, máy chủ mới hơn ${r.stale}, '
                  'kéo ${r.pulled}, chờ $pending');
            }
            emit(state.copyWith(
              status: SyncStatus.success,
              pendingCount: pending,
              lastSyncedAt: _meta.lastSync(),
              dataRevision:
                  state.dataRevision + (r.pulled + r.stale > 0 ? 1 : 0),
              clearError: true,
            ));
          },
        );
      } while (_rerun && _signedIn && !isClosed);
    } finally {
      _inFlight = null;
    }
  }

  void _cancelTimers() {
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
  }

  @override
  Future<void> close() async {
    _cancelTimers();
    await _connectivitySub?.cancel();
    return super.close();
  }
}