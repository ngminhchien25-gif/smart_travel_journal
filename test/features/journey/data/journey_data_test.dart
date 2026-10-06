import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/journey/data/datasources/journey_local_data_source.dart';
import 'package:smart_travel_journal/features/journey/data/journey_boxes.dart';
import 'package:smart_travel_journal/features/journey/data/models/journey_model.dart';
import 'package:smart_travel_journal/features/journey/data/models/journey_model_adapters.dart';
import 'package:smart_travel_journal/features/journey/data/models/track_point_model.dart';
import 'package:smart_travel_journal/features/journey/data/repositories/journey_repository_impl.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

final DateTime _t0 = DateTime.utc(2026, 10, 5, 8);

TrackPoint tp(double lat, double lng, {int sec = 0, double acc = 5}) =>
    TrackPoint(
      position: LatLng(lat, lng),
      accuracyM: acc,
      timestamp: _t0.add(Duration(seconds: sec)),
    );

Journey active({String id = 'j1', DateTime? startedAt}) =>
    Journey(id: id, name: 'Đi chơi', startedAt: startedAt ?? _t0);

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

void main() {
  late Directory dir;
  late Box<JourneyModel> journeysBox;
  late Box<TrackPointModel> trackBox;
  late JourneyLocalDataSourceImpl local;
  late JourneyRepositoryImpl repo;

  setUpAll(() {
    Hive
      ..registerAdapter(TrackPointModelAdapter())
      ..registerAdapter(JourneyModelAdapter());
  });

  Future<void> openAll() async {
    journeysBox = await Hive.openBox<JourneyModel>(JourneyBoxes.journeys);
    trackBox = await Hive.openBox<TrackPointModel>(JourneyBoxes.activeTrack);
    local = JourneyLocalDataSourceImpl(
        journeysBox: journeysBox, trackBox: trackBox);
    repo = JourneyRepositoryImpl(local);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('journey_hive_test');
    Hive.init(dir.path);
    await openAll();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  group('model', () {
    test('TrackPoint: entity -> model -> entity giữ nguyên', () {
      final TrackPoint p = tp(10.7769, 106.7009, sec: 30, acc: 12.5);
      expect(TrackPointModel.fromEntity(p).toEntity(), p);
    });

    test('Journey (có điểm, đã kết thúc): round-trip giữ nguyên', () {
      final Journey j = active().copyWith(
        endedAt: _t0.add(const Duration(hours: 1)),
        points: <TrackPoint>[tp(0, 0), tp(0.001, 0, sec: 60)],
        distanceM: 111.2,
      );
      expect(JourneyModel.fromEntity(j).toEntity(), j);
    });

    test('Journey đang ghi: endedAt vẫn là null', () {
      expect(JourneyModel.fromEntity(active()).toEntity().endedAt, isNull);
    });

    test('thời gian đọc ra luôn là UTC', () {
      final Journey j = JourneyModel.fromEntity(active()).toEntity();
      expect(j.startedAt.isUtc, isTrue);
    });
  });

  group('Hive adapter', () {
    test('ghi rồi đọc lại sau khi đóng và mở box (kể cả danh sách điểm)', () async {
      final Journey j = active().copyWith(
        endedAt: _t0.add(const Duration(hours: 1)),
        points: <TrackPoint>[tp(0, 0), tp(0.001, 0, sec: 60)],
        distanceM: 111.2,
      );
      await journeysBox.put('j1', JourneyModel.fromEntity(j));
      await trackBox.add(TrackPointModel.fromEntity(tp(1, 1)));
      await journeysBox.close();
      await trackBox.close();

      await openAll();
      expect(journeysBox.get('j1')!.toEntity(), j);
      expect(trackBox.length, 1);
    });
  });

  group('ghi hành trình', () {
    test('start lưu hành trình đang ghi', () async {
      unwrap(await repo.start(active()));
      expect(unwrap(await repo.getActiveJourney())!.id, 'j1');
    });

    test('chưa start: không có hành trình đang ghi', () async {
      expect(unwrap(await repo.getActiveJourney()), isNull);
    });

    test('appendPoint rồi lastPoint/getTrack trả đúng thứ tự', () async {
      unwrap(await repo.start(active()));
      unwrap(await repo.appendPoint('j1', tp(0, 0)));
      unwrap(await repo.appendPoint('j1', tp(0.001, 0, sec: 60)));

      expect(unwrap(await repo.lastPoint('j1'))!.position.latitude, 0.001);
      final List<TrackPoint> track = unwrap(await repo.getTrack('j1'));
      expect(track.map((TrackPoint p) => p.position.latitude),
          <double>[0, 0.001]);
    });

    test('lastPoint khi chưa có điểm = null', () async {
      unwrap(await repo.start(active()));
      expect(unwrap(await repo.lastPoint('j1')), isNull);
    });

    test('ghi điểm vào hành trình không đang ghi -> Left, không ghi', () async {
      unwrap(await repo.start(active()));
      expect((await repo.appendPoint('khac', tp(0, 0))).isLeft(), isTrue);
      expect((await repo.lastPoint('khac')).isLeft(), isTrue);
      expect((await repo.getTrack('khac')).isLeft(), isTrue);
      expect(trackBox, isEmpty);
    });

    test('điểm đã ghi còn nguyên sau khi đóng và mở lại box (app bị đóng)',
        () async {
      unwrap(await repo.start(active()));
      unwrap(await repo.appendPoint('j1', tp(0, 0)));
      unwrap(await repo.appendPoint('j1', tp(0.001, 0, sec: 60)));
      await journeysBox.close();
      await trackBox.close();

      await openAll(); 
      expect(unwrap(await repo.getActiveJourney())!.id, 'j1');
      expect(unwrap(await repo.getTrack('j1')), hasLength(2));
    });
  });

  group('kết thúc hành trình', () {
    Future<void> recordAndFinish() async {
      unwrap(await repo.start(active()));
      unwrap(await repo.appendPoint('j1', tp(0, 0)));
      unwrap(await repo.appendPoint('j1', tp(0.001, 0, sec: 60)));
      unwrap(await repo.finish(active().copyWith(
        endedAt: _t0.add(const Duration(minutes: 5)),
        points: <TrackPoint>[tp(0, 0), tp(0.001, 0, sec: 60)],
        distanceM: 111.2,
      )));
    }

    test('hết "đang ghi", dọn kho điểm, hành trình vào lịch sử', () async {
      await recordAndFinish();

      expect(unwrap(await repo.getActiveJourney()), isNull);
      expect(trackBox, isEmpty);
      final List<Journey> list = unwrap(await repo.getJourneys());
      expect(list.single.id, 'j1');
      expect(list.single.points, hasLength(2));
      expect(list.single.isSynced, isFalse);
    });

    test('cho phép start hành trình mới ngay sau khi kết thúc', () async {
      await recordAndFinish();
      unwrap(await repo.start(active(id: 'j2')));
      expect(unwrap(await repo.getActiveJourney())!.id, 'j2');
    });

    test('start dọn điểm mồ côi của lần ghi trước bị gián đoạn', () async {
      await trackBox.add(TrackPointModel.fromEntity(tp(9, 9)));
      unwrap(await repo.start(active()));
      expect(trackBox, isEmpty);
    });
  });

  group('danh sách và xóa', () {
    test('getJourneys: không gồm hành trình đang ghi, mới nhất trước', () async {
      unwrap(await repo.start(active(id: 'old', startedAt: _t0)));
      unwrap(await repo.finish(active(id: 'old', startedAt: _t0).copyWith(
        endedAt: _t0.add(const Duration(hours: 1)),
      )));

      final DateTime later = _t0.add(const Duration(days: 1));
      unwrap(await repo.start(active(id: 'new', startedAt: later)));
      unwrap(await repo.finish(active(id: 'new', startedAt: later).copyWith(
        endedAt: later.add(const Duration(hours: 1)),
      )));

      unwrap(await repo.start(active(id: 'dang-ghi')));

      expect(unwrap(await repo.getJourneys()).map((Journey j) => j.id),
          <String>['new', 'old']);
    });

    test('xóa mềm: còn trong box, không còn trong danh sách', () async {
      unwrap(await repo.start(active()));
      unwrap(await repo.finish(active().copyWith(
        endedAt: _t0.add(const Duration(hours: 1)),
      )));

      unwrap(await repo.deleteJourney('j1'));

      expect(journeysBox.get('j1')!.isDeleted, isTrue);
      expect(journeysBox.get('j1')!.isSynced, isFalse);
      expect(unwrap(await repo.getJourneys()), isEmpty);
    });

    test('xóa hành trình đang ghi -> Left', () async {
      unwrap(await repo.start(active()));
      expect((await repo.deleteJourney('j1')).isLeft(), isTrue);
    });

    test('xóa id không tồn tại hoặc đã xóa -> Left', () async {
      expect((await repo.deleteJourney('khong-co')).isLeft(), isTrue);

      unwrap(await repo.start(active()));
      unwrap(await repo.finish(active().copyWith(
        endedAt: _t0.add(const Duration(hours: 1)),
      )));
      unwrap(await repo.deleteJourney('j1'));
      expect((await repo.deleteJourney('j1')).isLeft(), isTrue);
    });
  });
}