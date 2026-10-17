import 'package:connectivity_plus/connectivity_plus.dart';

abstract interface class ConnectivityWatcher {
  Future<bool> get isOnline;

  Stream<bool> get onlineChanges;
}

bool hasConnection(List<ConnectivityResult> results) =>
    results.any((ConnectivityResult r) => r != ConnectivityResult.none);

class ConnectivityPlusWatcher implements ConnectivityWatcher {
  ConnectivityPlusWatcher(this._connectivity);

  final Connectivity _connectivity;

  @override
  Future<bool> get isOnline async =>
      hasConnection(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get onlineChanges =>
      _connectivity.onConnectivityChanged.map(hasConnection).distinct();
}