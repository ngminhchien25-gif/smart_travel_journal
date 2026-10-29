// test/features/insights/hive_trip_archive_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/data/hive_trip_archive.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_archive.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

void main() {
  late Directory dir;
  late Box<String> box;
  late HiveTripArchive archive;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('trip_archive_test');
    Hive.init(dir.path);
    box = await Hive.openBox<String>('t');
    archive = HiveTripArchive(box);
  });

  tearDown(() async {
    await box.close();
    await Hive.deleteBoxFromDisk('t');
    await dir.delete(recursive: true);
  });

  TrackPoint pt(double lat, double lon, int ms, {double acc = 5}) => TrackPoint(
        position: LatLng(lat, lon),
        accuracyM: acc,
        timestamp: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
      );

  test('lưu rồi đọc điểm thô: giữ nguyên thời điểm, tọa độ (6 chữ số) và sai số', () async {
    await archive.saveRaw('j1', <TrackPoint>[
      pt(10.7769001, 106.7009002, 1000, acc: 4.26),
      pt(10.777, 106.701, 6000),
    ]);

    final List<TrackPoint> back = archive.readRaw('j1')!;

    expect(back, hasLength(2));
    expect(back[0].timestamp.millisecondsSinceEpoch, 1000);
    expect(back[0].position.latitude, closeTo(10.7769001, 1e-6));
    expect(back[0].position.longitude, closeTo(106.7009002, 1e-6));
    expect(back[0].accuracyM, closeTo(4.3, 1e-9));
  });

  test('chưa lưu: readRaw trả null', () {
    expect(archive.readRaw('khong-co'), isNull);
  });

  test('dữ liệu thô bị hỏng: trả null thay vì ném lỗi', () async {
    await box.put('raw:j1', '{khong phai json');
    expect(archive.readRaw('j1'), isNull);
  });

  test('nhãn: thêm theo thứ tự, nhãn hiện tại là nhãn cuối', () async {
    await archive.addLabel('j1', 1000, 'walk');
    await archive.addLabel('j1', 5000, 'motorbike');

    expect(archive.readLabels('j1'), const <ModeLabelEvent>[
      ModeLabelEvent(1000, 'walk'),
      ModeLabelEvent(5000, 'motorbike'),
    ]);
    expect(archive.currentLabel('j1'), 'motorbike');
  });

  test('nhãn của hành trình khác nhau không lẫn vào nhau', () async {
    await archive.addLabel('j1', 1000, 'walk');
    await archive.addLabel('j2', 2000, 'bus');

    expect(archive.currentLabel('j1'), 'walk');
    expect(archive.currentLabel('j2'), 'bus');
    expect(archive.currentLabel('j3'), isNull);
  });
}