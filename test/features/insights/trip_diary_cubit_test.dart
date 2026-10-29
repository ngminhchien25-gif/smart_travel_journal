// test/features/insights/trip_diary_cubit_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/domain/stay_namer.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_archive.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_correction.dart';
import 'package:smart_travel_journal/features/insights/presentation/cubit/trip_diary_cubit.dart';
import 'package:smart_travel_journal/features/insights/presentation/cubit/trip_diary_state.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

import '../../helpers/trip_test_data.dart';

class FakeArchive implements TripArchive {
  final Map<String, List<TrackPoint>> raw = <String, List<TrackPoint>>{};

  @override
  Future<void> saveRaw(String id, List<TrackPoint> r) async => raw[id] = r;

  @override
  List<TrackPoint>? readRaw(String id) => raw[id];

  @override
  Future<void> addLabel(String id, int t, String m) async {}

  @override
  List<ModeLabelEvent> readLabels(String id) => const <ModeLabelEvent>[];
}

class FakeStore implements TripCorrectionStore {
  final Map<String, List<TripCorrection>> data = <String, List<TripCorrection>>{};
  bool failSave = false;

  @override
  List<TripCorrection> read(String id) => data[id] ?? const <TripCorrection>[];

  @override
  Future<void> save(String id, TripCorrection c) async {
    if (failSave) throw StateError('ổ đĩa đầy');
    data.putIfAbsent(id, () => <TripCorrection>[]).add(c);
  }
}

final Journey journey = Journey(
  id: 'j1',
  name: 'n',
  startedAt: baseTime.subtract(const Duration(seconds: 10)),
);

void main() {
  late FakeArchive archive;
  late FakeStore store;
  late List<TrackPoint> walk;
  late List<TrackPoint> motor;

  setUp(() {
    archive = FakeArchive();
    store = FakeStore();
    walk = line(speed: 1.4, count: 38, stepSec: 8);
    motor = line(
      lat0: walk.last.position.latitude + 40 / mPerDeg,
      speed: 12,
      count: 60,
      stepSec: 5,
      startSec: 1496,
    );
  });

  TripDiaryCubit build({NamedPlace? osmPlace, bool osmFails = false}) =>
      TripDiaryCubit(
        archive: archive,
        corrections: store,
        classifier: toyClassifier,
        namer: StayNamer(
          notes: () async => const <NamedPlace>[],
          osm: (LatLng c, double r) async => osmFails
              ? throw StateError('Overpass lỗi')
              : <NamedPlace>[if (osmPlace != null) osmPlace],
        ),
      );

  test('chưa có dữ liệu GPS đầy đủ: báo không phân tích được', () async {
    final TripDiaryCubit c = build();

    await c.load(journey);

    expect(c.state.status, TripDiaryStatus.unavailable);
    expect(c.state.message, isNotNull);
    await c.close();
  });

  test('phân tích ra ba đoạn và gán tên cho điểm dừng', () async {
    archive.raw['j1'] = <TrackPoint>[...walk, ...motor];
    final NamedPlace quan = NamedPlace(
      name: 'Quán A',
      position: LatLng(walk.last.position.latitude + 20 / mPerDeg, 106.7),
      fromNote: false,
    );
    final TripDiaryCubit c = build(osmPlace: quan);

    await c.load(journey);

    expect(c.state.status, TripDiaryStatus.ready);
    expect(c.state.segments.map((TripSegment s) => s.runtimeType).toList(),
        <Type>[TripLeg, TripStay, TripLeg]);
    final TripStay stay = c.state.segments[1] as TripStay;
    expect(c.state.places[stay.startMs]?.name, 'Quán A');
    await c.close();
  });

  test('nguồn tên địa điểm lỗi: vẫn phân tích được, điểm dừng chưa có tên', () async {
    archive.raw['j1'] = <TrackPoint>[...walk, ...motor];
    final TripDiaryCubit c = build(osmFails: true);

    await c.load(journey);

    expect(c.state.status, TripDiaryStatus.ready);
    expect(c.state.places, isEmpty);
    await c.close();
  });

  test('sửa phương tiện: lưu lại và có hiệu lực ngay', () async {
    archive.raw['j1'] = <TrackPoint>[...walk, ...motor];
    final TripDiaryCubit c = build();
    await c.load(journey);
    final TripLeg motorLeg = c.state.segments[2] as TripLeg;
    expect(motorLeg.mode, 'motor');

    await c.correct(motorLeg, 'motorbike');

    expect(store.read('j1'), hasLength(1));
    expect(effectiveMode(motorLeg, c.state.corrections), 'motorbike');
    await c.close();
  });

  test('lưu lỗi: vẫn đổi trên giao diện trong phiên này', () async {
    archive.raw['j1'] = <TrackPoint>[...walk, ...motor];
    store.failSave = true;
    final TripDiaryCubit c = build();
    await c.load(journey);

    await c.correct(c.state.segments[2] as TripLeg, 'bus');

    expect(c.state.corrections, hasLength(1));
    await c.close();
  });

  test('mở lại: đọc các lần sửa đã lưu', () async {
    archive.raw['j1'] = <TrackPoint>[...walk, ...motor];
    store.data['j1'] = <TripCorrection>[const TripCorrection(0, 1, 'bus')];
    final TripDiaryCubit c = build();

    await c.load(journey);

    expect(c.state.corrections, hasLength(1));
    await c.close();
  });
}