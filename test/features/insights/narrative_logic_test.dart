// test/features/insights/narrative_logic_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/domain/stay_namer.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_correction.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_narrative.dart';

final int t0 = DateTime.utc(2026, 10, 26, 1).millisecondsSinceEpoch;

String hhmm(int ms) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

TripLeg leg(int s, int e, String mode, double dist) => TripLeg(
      startMs: s, endMs: e, mode: mode, distanceM: dist, path: const <LatLng>[],
    );

TripStay stay(int s, int e) =>
    TripStay(startMs: s, endMs: e, position: const LatLng(10, 106.7));

TripGap gap(int s, int e) => TripGap(
      startMs: s, endMs: e, from: const LatLng(10, 106.7), to: const LatLng(10.01, 106.7),
    );

NamedPlace named(String name, {bool note = false}) =>
    NamedPlace(name: name, position: const LatLng(10, 106.7), fromNote: note);

List<TripSegment> trip() => <TripSegment>[
      leg(t0, t0 + 300000, 'walk', 414.4),
      stay(t0 + 300000, t0 + 1500000),
      leg(t0 + 1500000, t0 + 1800000, 'motor', 3540),
    ];

const Set<String> allowedKeys = <String>{
  'kind', 'start', 'minutes', 'mode', 'distance_m', 'place', 'place_source',
};

void main() {
  group('buildDiaryRequest', () {
    test('giờ địa phương, số phút làm tròn, tên điểm dừng được cắt khoảng trắng', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: trip(),
        places: <int, NamedPlace>{t0 + 300000: named(' Quán A ', note: true)},
      )!;

      expect(r.segments, hasLength(3));
      expect(r.segments[0].toJson(), <String, Object?>{
        'kind': 'leg', 'start': hhmm(t0), 'minutes': 5, 'mode': 'walk', 'distance_m': 414,
      });
      expect(r.segments[1].toJson(), <String, Object?>{
        'kind': 'stay', 'start': hhmm(t0 + 300000), 'minutes': 20,
        'place': 'Quán A', 'place_source': 'note',
      });
    });

    test('dữ liệu gửi đi chỉ có các trường được phép, không có tọa độ', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: trip(),
        places: <int, NamedPlace>{t0 + 300000: named('Quán A')},
      )!;

      expect(r.toJson().keys, <String>['date', 'segments']);
      for (final DiarySegmentData s in r.segments) {
        expect(allowedKeys.containsAll(s.toJson().keys), isTrue);
      }
    });

    test('khoảng mất tín hiệu bị bỏ qua', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: <TripSegment>[
          leg(t0, t0 + 300000, 'walk', 400),
          gap(t0 + 300000, t0 + 900000),
          leg(t0 + 900000, t0 + 1200000, 'walk', 400),
        ],
        places: const <int, NamedPlace>{},
      )!;

      expect(r.segments, hasLength(2));
    });

    test('lần sửa phương tiện được áp dụng', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: trip(),
        places: const <int, NamedPlace>{},
        corrections: <TripCorrection>[TripCorrection(t0 + 1500000, t0 + 1800000, 'motorbike')],
      )!;

      expect(r.segments[2].mode, 'motorbike');
    });

    test('không còn đoạn nào: null', () {
      expect(buildDiaryRequest(segments: const <TripSegment>[], places: const <int, NamedPlace>{}),
          isNull);
      expect(
        buildDiaryRequest(
          segments: <TripSegment>[gap(t0, t0 + 600000)],
          places: const <int, NamedPlace>{},
        ),
        isNull,
      );
    });

    test('tối đa 40 đoạn', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: <TripSegment>[
          for (int i = 0; i < 50; i++) leg(t0 + i * 600000, t0 + i * 600000 + 300000, 'walk', 100),
        ],
        places: const <int, NamedPlace>{},
      )!;

      expect(r.segments, hasLength(40));
    });

    test('tên địa điểm quá dài bị cắt còn 80 ký tự', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: <TripSegment>[stay(t0, t0 + 600000)],
        places: <int, NamedPlace>{t0: named('x' * 200)},
      )!;

      expect(r.segments.single.place, hasLength(80));
    });

    test('tên chỉ gồm khoảng trắng: coi như không có tên', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: <TripSegment>[stay(t0, t0 + 600000)],
        places: <int, NamedPlace>{t0: named('   ')},
      )!;

      expect(r.segments.single.place, isNull);
      expect(r.segments.single.toJson().containsKey('place_source'), isFalse);
    });

    test('dấu vân tay đổi khi nội dung gửi đi đổi', () {
      DiaryRequest build(String mode) => buildDiaryRequest(
            segments: trip(),
            places: const <int, NamedPlace>{},
            corrections: <TripCorrection>[TripCorrection(t0 + 1500000, t0 + 1800000, mode)],
          )!;

      expect(build('bus').fingerprint, build('bus').fingerprint);
      expect(build('bus').fingerprint, isNot(build('car').fingerprint));
    });
  });

  group('templateNarrative', () {
    test('ba đoạn: nối bằng dấu phẩy và "rồi", viết hoa chữ đầu, có dấu chấm cuối', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: trip(),
        places: <int, NamedPlace>{t0 + 300000: named('Quán A')},
      )!;

      final TripNarrative n = templateNarrative(r);

      expect(
        n.summary,
        'Đi bộ 5 phút (414 m), dừng 20 phút tại Quán A, rồi đi xe cơ giới 5 phút (3,54 km).',
      );
      final List<String> d = r.date.split('-');
      expect(n.title, 'Hành trình ngày ${d[2]}/${d[1]}');
      expect(n.source, NarrativeSource.template);
    });

    test('dùng phương tiện đã sửa', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: trip(),
        places: const <int, NamedPlace>{},
        corrections: <TripCorrection>[TripCorrection(t0 + 1500000, t0 + 1800000, 'motorbike')],
      )!;

      expect(templateNarrative(r).summary, contains('đi xe máy'));
    });

    test('điểm dừng không có tên: chỉ nói thời gian dừng', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: <TripSegment>[stay(t0, t0 + 1200000)],
        places: const <int, NamedPlace>{},
      )!;

      expect(templateNarrative(r).summary, 'Dừng 20 phút.');
    });

    test('thời gian dài: giờ và phút; tròn giờ thì bỏ phần phút', () {
      DiaryRequest one(int minutes) => buildDiaryRequest(
            segments: <TripSegment>[stay(t0, t0 + minutes * 60000)],
            places: const <int, NamedPlace>{},
          )!;

      expect(templateNarrative(one(125)).summary, 'Dừng 2 giờ 05 phút.');
      expect(templateNarrative(one(60)).summary, 'Dừng 1 giờ.');
    });

    test('đoạn chưa phân loại được: "di chuyển"', () {
      final DiaryRequest r = buildDiaryRequest(
        segments: <TripSegment>[leg(t0, t0 + 120000, 'unknown', 97)],
        places: const <int, NamedPlace>{},
      )!;

      expect(templateNarrative(r).summary, 'Di chuyển 2 phút (97 m).');
    });
  });

  test('toJson mã hóa được sang JSON', () {
    final DiaryRequest r = buildDiaryRequest(segments: trip(), places: const <int, NamedPlace>{})!;
    expect(() => jsonEncode(r.toJson()), returnsNormally);
  });
}