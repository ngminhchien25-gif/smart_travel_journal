import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:smart_travel_journal/core/geo/geo_utils.dart';

void main() {
  group('haversineM', () {
    test('cùng một điểm = 0 m', () {
      const LatLng p = LatLng(10.7769, 106.7009);
      expect(haversineM(p, p), 0);
    });

    test('1 độ vĩ tuyến ≈ 111.195 m (R = 6371 km)', () {
      expect(
        haversineM(const LatLng(0, 0), const LatLng(1, 0)),
        closeTo(111195, 50),
      );
    });

    test('1 độ kinh tuyến tại xích đạo ≈ 111.195 m', () {
      expect(
        haversineM(const LatLng(0, 0), const LatLng(0, 1)),
        closeTo(111195, 50),
      );
    });

    test('đối xứng: d(a,b) == d(b,a)', () {
      const LatLng a = LatLng(10.7769, 106.7009);
      const LatLng b = LatLng(21.0285, 105.8542);
      expect(haversineM(a, b), closeTo(haversineM(b, a), 1e-6));
    });

    test('TP.HCM – Hà Nội ≈ 1.140–1.160 km đường chim bay', () {
      final double d = haversineM(
        const LatLng(10.7769, 106.7009),
        const LatLng(21.0285, 105.8542),
      );
      expect(d, inInclusiveRange(1140000, 1160000));
    });
  });

  group('withinRadius', () {
    const LatLng origin = LatLng(0, 0);
    LatLng pos(LatLng p) => p;

    test('loại điểm ngoài hình chữ nhật bao', () {
      // 0,01° vĩ ≈ 1.112 m
      const List<LatLng> pts = <LatLng>[LatLng(0.01, 0)];
      expect(withinRadius<LatLng>(pts, pos, origin, 1000), isEmpty);
      expect(withinRadius<LatLng>(pts, pos, origin, 1200), hasLength(1));
    });

    test('loại điểm nằm ở góc hình chữ nhật nhưng ngoài hình tròn', () {
      // (0,0085; 0,0085) nằm trong hình chữ nhật 1 km, nhưng cách ≈ 1.336 m
      const List<LatLng> pts = <LatLng>[LatLng(0.0085, 0.0085)];
      expect(withinRadius<LatLng>(pts, pos, origin, 1000), isEmpty);
    });

    test('sắp xếp tăng dần theo khoảng cách', () {
      const List<LatLng> pts = <LatLng>[
        LatLng(0.006, 0),
        LatLng(0.001, 0),
        LatLng(0.003, 0),
      ];
      final result = withinRadius<LatLng>(pts, pos, origin, 1000);
      expect(result.map((r) => r.item.latitude).toList(), <double>[0.001, 0.003, 0.006]);
      expect(result.first.distanceM, lessThan(result.last.distanceM));
    });

    test('danh sách rỗng -> rỗng', () {
      expect(withinRadius<LatLng>(const <LatLng>[], pos, origin, 1000), isEmpty);
    });

    test('không chia cho 0 gần cực', () {
      expect(
        () => withinRadius<LatLng>(
          const <LatLng>[LatLng(89.9999, 10)],
          pos,
          const LatLng(90, 0),
          1000,
        ),
        returnsNormally,
      );
    });
  });
}