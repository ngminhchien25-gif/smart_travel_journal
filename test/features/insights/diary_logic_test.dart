// test/features/insights/diary_logic_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/data/hive_trip_correction_store.dart';
import 'package:smart_travel_journal/features/insights/domain/stay_namer.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_correction.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_summary.dart';

import '../../helpers/trip_test_data.dart';

LatLng north(double m) => LatLng(10.0 + m / mPerDeg, 106.7);

NamedPlace place(String name, LatLng p, {bool note = false}) =>
    NamedPlace(name: name, position: p, fromNote: note);

TripLeg leg(int startMs, int endMs, String mode, double dist) => TripLeg(
      startMs: startMs,
      endMs: endMs,
      mode: mode,
      distanceM: dist,
      path: const <LatLng>[],
    );

void main() {
  group('effectiveMode', () {
    final TripLeg l = leg(0, 100000, 'motor', 500);

    test('không có lần sửa: dùng phương tiện của mô hình', () {
      expect(effectiveMode(l, const <TripCorrection>[]), 'motor');
    });

    test('lần sửa chứa điểm giữa chặng: dùng phương tiện đã sửa', () {
      expect(effectiveMode(l, const <TripCorrection>[
        TripCorrection(0, 100000, 'motorbike'),
      ]), 'motorbike');
    });

    test('nhiều lần sửa chồng nhau: lần sau cùng thắng', () {
      expect(effectiveMode(l, const <TripCorrection>[
        TripCorrection(0, 100000, 'car'),
        TripCorrection(0, 100000, 'bus'),
      ]), 'bus');
    });

    test('lần sửa không chứa điểm giữa chặng: bỏ qua', () {
      expect(effectiveMode(l, const <TripCorrection>[
        TripCorrection(0, 20000, 'bus'),
      ]), 'motor');
    });
  });

  group('summarizeTrip', () {
    final List<TripSegment> segs = <TripSegment>[
      leg(0, 300000, 'walk', 400),
      const TripStay(startMs: 300000, endMs: 1500000, position: LatLng(10, 106.7)),
      leg(1500000, 1800000, 'motor', 3500),
      const TripGap(
          startMs: 1800000, endMs: 2400000, from: LatLng(10, 106.7), to: LatLng(10.03, 106.7)),
    ];

    test('tổng theo phương tiện, số điểm dừng và thời gian', () {
      final TripSummary s = summarizeTrip(segs);

      expect(s.distanceByMode, <String, double>{'walk': 400, 'motor': 3500});
      expect(s.totalDistanceM, 3900);
      expect(s.stayCount, 1);
      expect(s.stayTime, const Duration(minutes: 20));
      expect(s.movingTime, const Duration(minutes: 10));
    });

    test('lần sửa được tính vào tổng', () {
      final TripSummary s = summarizeTrip(segs, corrections: const <TripCorrection>[
        TripCorrection(1500000, 1800000, 'motorbike'),
      ]);

      expect(s.distanceByMode, <String, double>{'walk': 400, 'motorbike': 3500});
    });
  });

  group('StayNamer', () {
    StayNamer build({
      List<NamedPlace> notes = const <NamedPlace>[],
      List<NamedPlace> osm = const <NamedPlace>[],
      bool failNotes = false,
      bool failOsm = false,
    }) =>
        StayNamer(
          notes: () async => failNotes ? throw StateError('lỗi') : notes,
          osm: (LatLng c, double r) async => failOsm ? throw StateError('lỗi') : osm,
        );

    final LatLng here = north(0);

    test('ghi chú gần được ưu tiên hơn địa điểm OSM, dù OSM gần hơn', () async {
      final NamedPlace? p = await build(
        notes: <NamedPlace>[place('Quán của tôi', north(30), note: true)],
        osm: <NamedPlace>[place('Quán OSM', north(5))],
      ).resolve(here);

      expect(p?.name, 'Quán của tôi');
      expect(p?.fromNote, isTrue);
    });

    test('ghi chú quá xa (trên 50 m): chuyển sang OSM', () async {
      final NamedPlace? p = await build(
        notes: <NamedPlace>[place('Xa', north(80), note: true)],
        osm: <NamedPlace>[place('Quán OSM', north(40))],
      ).resolve(here);

      expect(p?.name, 'Quán OSM');
    });

    test('OSM quá xa (trên 60 m): không có tên', () async {
      final NamedPlace? p = await build(
        osm: <NamedPlace>[place('Xa', north(75))],
      ).resolve(here);

      expect(p, isNull);
    });

    test('chọn địa điểm gần nhất trong các ứng viên', () async {
      final NamedPlace? p = await build(osm: <NamedPlace>[
        place('B', north(50)),
        place('A', north(10)),
      ]).resolve(here);

      expect(p?.name, 'A');
    });

    test('bỏ qua địa điểm không có tên', () async {
      final NamedPlace? p = await build(osm: <NamedPlace>[
        place('  ', north(5)),
        place('Có tên', north(20)),
      ]).resolve(here);

      expect(p?.name, 'Có tên');
    });

    test('một nguồn lỗi: nguồn kia vẫn dùng được, không ném lỗi', () async {
      final NamedPlace? p = await build(
        failNotes: true,
        osm: <NamedPlace>[place('Quán OSM', north(10))],
      ).resolve(here);

      expect(p?.name, 'Quán OSM');
      expect(await build(failNotes: true, failOsm: true).resolve(here), isNull);
    });
  });

  group('HiveTripCorrectionStore', () {
    late Directory dir;
    late Box<String> box;
    late HiveTripCorrectionStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('trip_corr_test');
      Hive.init(dir.path);
      box = await Hive.openBox<String>('c');
      store = HiveTripCorrectionStore(box);
    });

    tearDown(() async {
      await box.close();
      await Hive.deleteBoxFromDisk('c');
      await dir.delete(recursive: true);
    });

    test('lưu rồi đọc lại theo thứ tự, tách theo hành trình', () async {
      await store.save('j1', const TripCorrection(0, 100, 'bus'));
      await store.save('j1', const TripCorrection(100, 200, 'walk'));
      await store.save('j2', const TripCorrection(0, 50, 'car'));

      expect(store.read('j1'), const <TripCorrection>[
        TripCorrection(0, 100, 'bus'),
        TripCorrection(100, 200, 'walk'),
      ]);
      expect(store.read('j2'), const <TripCorrection>[TripCorrection(0, 50, 'car')]);
      expect(store.read('j3'), isEmpty);
    });

    test('dữ liệu hỏng: trả rỗng thay vì ném lỗi', () async {
      await box.put('corr:j1', 'không phải json');
      expect(store.read('j1'), isEmpty);
    });
  });
}