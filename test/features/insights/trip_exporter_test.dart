// test/features/insights/trip_exporter_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_archive.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_exporter.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/journey/domain/repositories/journey_repository.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/get_journeys.dart';

class FakeRepo extends Fake implements JourneyRepository {
  FakeRepo(this.journeys);

  final List<Journey> journeys;

  @override
  Future<Either<Failure, List<Journey>>> getJourneys() async =>
      Right<Failure, List<Journey>>(journeys);
}

class MemoryArchive implements TripArchive {
  final Map<String, List<TrackPoint>> raw = <String, List<TrackPoint>>{};
  final Map<String, List<ModeLabelEvent>> labels = <String, List<ModeLabelEvent>>{};

  @override
  Future<void> saveRaw(String id, List<TrackPoint> r) async => raw[id] = r;

  @override
  List<TrackPoint>? readRaw(String id) => raw[id];

  @override
  Future<void> addLabel(String id, int t, String m) async =>
      labels.putIfAbsent(id, () => <ModeLabelEvent>[]).add(ModeLabelEvent(t, m));

  @override
  List<ModeLabelEvent> readLabels(String id) => labels[id] ?? const <ModeLabelEvent>[];
}

TrackPoint pt(double lat, int ms) => TrackPoint(
      position: LatLng(lat, 106.7),
      accuracyM: 5,
      timestamp: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    );

Journey journey(String id, int day) => Journey(
      id: id,
      name: 'Chuyến $id',
      startedAt: DateTime.utc(2026, 10, day),
      endedAt: DateTime.utc(2026, 10, day, 1),
    );

void main() {
  late Directory dir;
  late MemoryArchive archive;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('trip_export_test');
    archive = MemoryArchive();
  });

  tearDown(() => dir.delete(recursive: true));

  TripExporter build(List<Journey> journeys) => TripExporter(
        getJourneys: GetJourneys(FakeRepo(journeys)),
        archive: archive,
        directory: () async => dir,
        clock: () => DateTime.utc(2026, 10, 28),
      );

  test('xuất chuyến có dữ liệu thô kèm nhãn, theo thứ tự cũ đến mới', () async {
    // getJourneys trả mới nhất trước.
    archive.raw['b'] = <TrackPoint>[pt(10.0, 1000), pt(10.001, 6000)];
    archive.raw['a'] = <TrackPoint>[pt(10.0, 1000), pt(10.002, 6000)];
    await archive.addLabel('a', 1000, 'walk');

    final result = await build(<Journey>[journey('b', 27), journey('a', 26)]).export();

    final ExportResult r = result.getOrElse((_) => fail('Mong đợi Right'));
    expect(r.tripCount, 2);
    expect(r.pointCount, 4);

    final Map<String, dynamic> json =
        jsonDecode(File(r.path).readAsStringSync()) as Map<String, dynamic>;
    expect(json['app'], 'diago');
    final List<dynamic> trips = json['trips'] as List<dynamic>;
    expect((trips[0] as Map<String, dynamic>)['id'], 'a');
    expect((trips[1] as Map<String, dynamic>)['id'], 'b');
    expect((trips[0] as Map<String, dynamic>)['labels'], <dynamic>[
      <dynamic>[1000, 'walk'],
    ]);
  });

  test('chuyến cũ chưa có dữ liệu thô bị bỏ và được đếm', () async {
    archive.raw['new'] = <TrackPoint>[pt(10.0, 1000), pt(10.001, 6000)];

    final result = await build(<Journey>[journey('new', 27), journey('old', 20)]).export();

    final ExportResult r = result.getOrElse((_) => fail('Mong đợi Right'));
    expect(r.tripCount, 1);
    expect(r.skippedCount, 1);
  });

  test('không chuyến nào có dữ liệu thô: báo lỗi dễ hiểu, không tạo tệp', () async {
    final result = await build(<Journey>[journey('old', 20)]).export();

    expect(result.isLeft(), isTrue);
    expect(dir.listSync(), isEmpty);
  });
}