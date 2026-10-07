import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/journey/presentation/journey_format.dart';

void main() {
  group('formatDistance', () {
    test('dưới 1 km hiện mét, làm tròn', () {
      expect(formatDistance(0), '0 m');
      expect(formatDistance(123.4), '123 m');
      expect(formatDistance(999.4), '999 m');
    });

    test('từ 1 km hiện km, dấu phẩy thập phân', () {
      expect(formatDistance(1000), '1,00 km');
      expect(formatDistance(1250), '1,25 km');
      expect(formatDistance(12345), '12,35 km');
    });
  });

  group('formatDuration', () {
    test('dưới 1 phút hiện giây', () {
      expect(formatDuration(const Duration(seconds: 30)), '30 giây');
      expect(formatDuration(Duration.zero), '0 giây');
    });

    test('dưới 1 giờ hiện phút', () {
      expect(formatDuration(const Duration(minutes: 45, seconds: 59)), '45 phút');
    });

    test('từ 1 giờ hiện giờ và phút 2 chữ số', () {
      expect(formatDuration(const Duration(hours: 1, minutes: 2)), '1 giờ 02 phút');
      expect(formatDuration(const Duration(minutes: 90)), '1 giờ 30 phút');
      expect(formatDuration(const Duration(hours: 10)), '10 giờ 00 phút');
    });
  });

  test('formatDateTime và formatTime thêm số 0 đứng đầu', () {
    final DateTime t = DateTime(2026, 10, 5, 8, 5);
    expect(formatDateTime(t), '05/10/2026 08:05');
    expect(formatTime(t), '08:05');
  });
}