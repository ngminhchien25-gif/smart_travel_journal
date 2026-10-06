import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/geo/track_utils.dart';

void main() {
  LatLng pos(LatLng p) => p;

  group('distanceToSegmentM', () {
    test('điểm nằm trên đoạn -> ≈ 0', () {
      expect(
        distanceToSegmentM(
          const LatLng(0.0005, 0),
          const LatLng(0, 0),
          const LatLng(0.001, 0),
        ),
        closeTo(0, 0.01),
      );
    });

    test('lệch 0,0001° kinh độ tại xích đạo ≈ 11,13 m', () {
      expect(
        distanceToSegmentM(
          const LatLng(0.0005, 0.0001),
          const LatLng(0, 0),
          const LatLng(0.001, 0),
        ),
        closeTo(11.13, 0.1),
      );
    });

    test('điểm vượt quá đầu mút: tính tới đầu mút gần nhất, không phải đường thẳng',
        () {
      expect(
        distanceToSegmentM(
          const LatLng(-0.001, 0),
          const LatLng(0, 0),
          const LatLng(0.001, 0),
        ),
        closeTo(111.3, 0.5),
      );
    });

    test('đoạn suy biến (a trùng b) -> khoảng cách tới điểm', () {
      expect(
        distanceToSegmentM(
          const LatLng(0.001, 0),
          const LatLng(0, 0),
          const LatLng(0, 0),
        ),
        closeTo(111.3, 0.5),
      );
    });
  });

  group('trackLengthM', () {
    test('rỗng hoặc 1 điểm = 0', () {
      expect(trackLengthM(const <LatLng>[]), 0);
      expect(trackLengthM(const <LatLng>[LatLng(1, 1)]), 0);
    });

    test('hai đoạn vuông góc ≈ 222,4 m', () {
      expect(
        trackLengthM(const <LatLng>[
          LatLng(0, 0),
          LatLng(0.001, 0),
          LatLng(0.001, 0.001),
        ]),
        closeTo(222.4, 1),
      );
    });
  });

  group('simplifyTrack', () {
    test('ít hơn 3 điểm: trả nguyên', () {
      const List<LatLng> two = <LatLng>[LatLng(0, 0), LatLng(1, 1)];
      expect(simplifyTrack<LatLng>(two, pos), two);
      expect(simplifyTrack<LatLng>(const <LatLng>[], pos), isEmpty);
    });

    test('các điểm thẳng hàng: chỉ còn hai đầu mút', () {
      final List<LatLng> line = <LatLng>[
        for (int i = 0; i <= 10; i++) LatLng(i * 0.0001, 0),
      ];
      final List<LatLng> r = simplifyTrack<LatLng>(line, pos);
      expect(r, <LatLng>[line.first, line.last]);
    });

    test('góc vuông (lệch ≈ 78 m) được giữ', () {
      const List<LatLng> corner = <LatLng>[
        LatLng(0, 0),
        LatLng(0, 0.001),
        LatLng(0.001, 0.001),
      ];
      expect(simplifyTrack<LatLng>(corner, pos), corner);
    });

    test('ε lớn hơn độ lệch: bỏ điểm góc', () {
      const List<LatLng> corner = <LatLng>[
        LatLng(0, 0),
        LatLng(0, 0.001),
        LatLng(0.001, 0.001),
      ];
      expect(
        simplifyTrack<LatLng>(corner, pos, epsilonM: 200),
        <LatLng>[corner.first, corner.last],
      );
    });

    test('độ lệch ≈ 2,2 m: bỏ với ε = 5, giữ với ε = 1', () {
      const List<LatLng> slight = <LatLng>[
        LatLng(0, 0),
        LatLng(0.0005, 0.00002),
        LatLng(0.001, 0),
      ];
      expect(simplifyTrack<LatLng>(slight, pos, epsilonM: 5), hasLength(2));
      expect(simplifyTrack<LatLng>(slight, pos, epsilonM: 1), hasLength(3));
    });

    test('luôn giữ hai đầu mút và giữ nguyên thứ tự', () {
      const List<LatLng> zigzag = <LatLng>[
        LatLng(0, 0),
        LatLng(0.001, 0.001),
        LatLng(0.002, 0),
        LatLng(0.003, 0.001),
        LatLng(0.004, 0),
      ];
      final List<LatLng> r = simplifyTrack<LatLng>(zigzag, pos);
      expect(r.first, zigzag.first);
      expect(r.last, zigzag.last);
      int cursor = 0;
      for (final LatLng p in r) {
        cursor = zigzag.indexOf(p, cursor) + 1;
        expect(cursor, greaterThan(0));
      }
    });

    test('generic: giữ nguyên đối tượng gốc (không chỉ tọa độ)', () {
      final List<({LatLng p, int tag})> items = <({LatLng p, int tag})>[
        for (int i = 0; i <= 4; i++) (p: LatLng(i * 0.0001, 0), tag: i),
      ];
      final r = simplifyTrack<({LatLng p, int tag})>(items, (e) => e.p);
      expect(r.map((e) => e.tag), <int>[0, 4]);
    });
  });
}