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
    DateTime Function()? clock,
    Future<bool> Function()? hasSession,
  })  : _runSync = runSync,
        _localData = localData,
        _meta = meta,
        _connectivity = connectivity,
        _backoff = backoff,
        _clock = clock ?? DateTime.now,
        _hasSession = hasSession,
        super(const SyncState());

  final Duration debounce;

  final RunSync _runSync;
  final LocalUserData _localData;
  final SyncMeta _meta;
  final ConnectivityWatcher _connectivity;
  final Duration Function(int failures) _backoff;
  final DateTime Function() _clock;

  final Future<bool> Function()? _hasSession;

  Timer? _debounceTimer;
  Timer? _retryTimer;
  StreamSubscription<bool>? _connectivitySub;
  Future<void>? _inFlight;
  bool _signedIn = false;
  bool _paused = false;
  int _epoch = 0;
  bool _online = true;
  bool _rerun = false;
  int _failures = 0;

  void _trace(String message) {
    if (kDebugMode) debugPrint('[sync] $message');
  }

  Future<void> start() async {
    _online = await _connectivity.isOnline;
    if (isClosed) return;
    await _connectivitySub?.cancel();
    _connectivitySub = _connectivity.onlineChanges.listen(_onConnectivity);
    emit(state.copyWith(lastSyncedAt: _meta.lastSync()));

    if (await _ensureSignedIn()) {
      _trace('start: đã có phiên đăng nhập');
      unawaited(syncNow());
    }
  }

  void _onConnectivity(bool online) {
    final bool regained = online && !_online;
    _online = online;
    if (regained) unawaited(syncNow());
  }

  void setSignedIn(bool signedIn) {
    _trace('setSignedIn($signedIn)');
    _epoch++;
    _cancelTimers();
    _failures = 0;
    if (signedIn) {
      _paused = false;
      if (_signedIn) return;
      _signedIn = true;
      unawaited(syncNow());
    } else {
      _signedIn = false;
      _paused = false;
      emit(const SyncState());
    }
  }

  Future<bool> _ensureSignedIn() async {
    if (_signedIn) return true;
    final Future<bool> Function()? check = _hasSession;
    if (check == null || _paused) return false;

    final int epoch = _epoch;
    final bool has = await check();
    if (epoch != _epoch || isClosed) return _signedIn;
    if (!has || _paused) return false;

    _signedIn = true;
    _trace('phát hiện phiên đăng nhập đang có hiệu lực, bật đồng bộ');
    return true;
  }

  Future<void> pause() async {
    _epoch++;
    _signedIn = false;
    _paused = true;
    _cancelTimers();
    final Future<void>? running = _inFlight;
    if (running != null) await running;
  }

  void requestSync() {
    if (!_signedIn) {
      unawaited(_ensureSignedIn().then((bool ok) {
        if (ok && !isClosed) {
          requestSync();
        } else {
          _trace('requestSync bị bỏ: chưa đăng nhập');
        }
      }));
      return;
    }
    _trace('requestSync: hẹn đồng bộ sau ${debounce.inMilliseconds} ms');
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, syncNow);
  }

  Future<void> refreshPending() async {
    final int n = await _localData.unsyncedCount();
    _trace('refreshPending: $n chờ (trên giao diện đang là ${state.pendingCount})');
    if (!isClosed && n != state.pendingCount) emit(state.copyWith(pendingCount: n));
  }

  Future<void> syncNow() async {
    if (!await _ensureSignedIn()) {
      _trace('syncNow bị bỏ: chưa đăng nhập');
      return;
    }
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    _online = await _connectivity.isOnline;
    if (isClosed || !_signedIn) return;
    if (!_online) {
      _trace('syncNow bị bỏ: ngoại tuyến');
      return refreshPending();
    }

    final Future<void>? running = _inFlight;
    if (running != null) {
      _trace('syncNow: đang có lượt chạy, hẹn chạy lại ngay sau đó');
      _rerun = true;
      return running;
    }
    _trace('bắt đầu lượt đồng bộ');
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
            _trace('lỗi: ${f.message}; thử lại sau ${wait.inSeconds}s');
            emit(state.copyWith(
              status: SyncStatus.failure,
              errorMessage: f.message,
              pendingCount: pending,
            ));
            _retryTimer = Timer(wait, syncNow);
          },
          (SyncResult r) {
            _failures = 0;
            _trace('xong: đẩy ${r.pushed}, máy chủ mới hơn ${r.stale}, '
                'kéo ${r.pulled}, chờ $pending');
            emit(state.copyWith(
              status: SyncStatus.success,
              pendingCount: pending,
              lastSyncedAt: _clock().toUtc(),
              dataRevision: state.dataRevision +
                  (r.pushed + r.pulled + r.stale > 0 ? 1 : 0),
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