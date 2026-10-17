import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/sync/domain/sync_backoff.dart';

void main() {
  test('tăng gấp đôi: 2, 4, 8, 16 giây', () {
    expect(<int>[for (int i = 1; i <= 4; i++) syncBackoff(i).inSeconds],
        <int>[2, 4, 8, 16]);
  });

  test('tối đa 5 phút', () {
    expect(syncBackoff(8).inSeconds, 256);
    expect(syncBackoff(9).inSeconds, 300);
    expect(syncBackoff(10).inSeconds, 300);
  });

  test('lỗi kéo dài hàng trăm lần không tràn số', () {
    expect(syncBackoff(100).inSeconds, 300);
    expect(syncBackoff(100000).inSeconds, 300);
  });

  test('số lần lỗi không hợp lệ (≤ 0) được coi như lần đầu', () {
    expect(syncBackoff(0).inSeconds, 2);
    expect(syncBackoff(-5).inSeconds, 2);
  });
}