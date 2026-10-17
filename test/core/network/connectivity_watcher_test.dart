import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/core/network/connectivity_watcher.dart';

void main() {
  test('hasConnection: có ít nhất một kết nối khác "none"', () {
    expect(hasConnection(<ConnectivityResult>[ConnectivityResult.wifi]), isTrue);
    expect(hasConnection(<ConnectivityResult>[ConnectivityResult.mobile]), isTrue);
    expect(
      hasConnection(<ConnectivityResult>[ConnectivityResult.none, ConnectivityResult.mobile]),
      isTrue,
    );
  });

  test('hasConnection: không có gì hoặc chỉ "none" là ngoại tuyến', () {
    expect(hasConnection(<ConnectivityResult>[]), isFalse);
    expect(hasConnection(<ConnectivityResult>[ConnectivityResult.none]), isFalse);
  });
}