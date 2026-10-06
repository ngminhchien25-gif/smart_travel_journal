import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/journey/domain/gps_point_filter.dart';
import 'package:smart_travel_journal/features/journey/domain/repositories/journey_repository.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/finish_journey.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/record_track_point.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/start_journey.dart';

final DateTime _t0 = DateTime.utc(2026, 10, 5, 8);

TrackPoint tp(double lat, double lng, {int sec = 0, double acc = 5}) =>
    TrackPoint(
      position: LatLng(lat, lng),
      accuracyM: acc,
      timestamp: _t0.add(Duration(seconds: sec)),
    );

class FakeJourneyRepository implements JourneyRepository {
  Journey? active;
  final List<TrackPoint> track = <TrackPoint>[];
  final List<Journey> finished = <Journey>[];
  int finishCalls = 0;
  @override
  Future<Either<Failure, Unit>> discardActive(String id) async {
    active = null;
    track.clear();
    return const Right<Failure, Unit>(unit);
  }
  @override
  Future<Either<Failure, Journey>> start(Journey journey) async {
    active = journey;
    track.clear();
    return Right<Failure, Journey>(journey);
  }

  @override
  Future<Either<Failure, Journey?>> getActiveJourney() async =>
      Right<Failure, Journey?>(active);

  @override
  Future<Either<Failure, Unit>> appendPoint(String id, TrackPoint p) async {
    track.add(p);
    return const Right<Failure, Unit>(unit);
  }

  @override
  Future<Either<Failure, TrackPoint?>> lastPoint(String id) async =>
      Right<Failure, TrackPoint?>(track.isEmpty ? null : track.last);

  @override
  Future<Either<Failure, List<TrackPoint>>> getTrack(String id) async =>
      Right<Failure, List<TrackPoint>>(List<TrackPoint>.of(track));

  @override
  Future<Either<Failure, Journey>> finish(Journey j) async {
    finishCalls++;
    finished.add(j);
    active = null;
    track.clear();
    return Right<Failure, Journey>(j);
  }

  @override
  Future<Either<Failure, List<Journey>>> getJourneys() async =>
      Right<Failure, List<Journey>>(List<Journey>.of(finished));

  @override
  Future<Either<Failure, Unit>> deleteJourney(String id) async =>
      const Right<Failure, Unit>(unit);
}

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

Failure unwrapLeft<T>(Either<Failure, T> e) => e.fold<Failure>(
      (Failure f) => f,
      (T v) => fail('Mong đợi Left, nhận Right($v)'),
    );

void main() {
  group('Journey', () {
    test('isActive theo endedAt', () {
      final Journey j = Journey(id: '1', name: 'A', startedAt: _t0);
      expect(j.isActive, isTrue);
      expect(j.copyWith(endedAt: _t0.add(const Duration(hours: 1))).isActive,
          isFalse);
    });

    test('duration = endedAt - startedAt', () {
      final Journey j = Journey(
        id: '1',
        name: 'A',
        startedAt: _t0,
        endedAt: _t0.add(const Duration(minutes: 90)),
      );
      expect(j.duration, const Duration(minutes: 90));
    });

    test('copyWith giữ id và startedAt', () {
      final Journey j = Journey(id: '1', name: 'A', startedAt: _t0);
      final Journey c = j.copyWith(name: 'B', distanceM: 5);
      expect(c.id, '1');
      expect(c.startedAt, _t0);
      expect(c.name, 'B');
    });
  });

  group('GpsPointFilter', () {
    const GpsPointFilter f = GpsPointFilter();

    test('điểm đầu tiên được nhận nếu đủ chính xác', () {
      expect(f.accept(tp(0, 0), null), isTrue);
    });

    test('sai số 30 m nhận, 31 m bỏ (ngưỡng mặc định 30)', () {
      expect(f.accept(tp(0, 0, acc: 30), null), isTrue);
      expect(f.accept(tp(0, 0, acc: 31), null), isFalse);
    });

    test('điểm nhảy: 111 m trong 1 s (111 m/s) bị bỏ', () {
      expect(f.accept(tp(0.001, 0, sec: 1), tp(0, 0)), isFalse);
    });

    test('chưa đi đủ xa (≈ 5,6 m < 10 m) bị bỏ', () {
      expect(f.accept(tp(0.00005, 0, sec: 10), tp(0, 0)), isFalse);
    });

    test('đi đủ xa với vận tốc hợp lý (≈ 22 m trong 10 s) được nhận', () {
      expect(f.accept(tp(0.0002, 0, sec: 10), tp(0, 0)), isTrue);
    });

    test('trùng hoặc ngược thời gian bị bỏ', () {
      expect(f.accept(tp(0.0002, 0, sec: 0), tp(0, 0, sec: 0)), isFalse);
      expect(f.accept(tp(0.0002, 0, sec: 5), tp(0, 0, sec: 10)), isFalse);
    });

    test('ngưỡng tùy chỉnh có hiệu lực', () {
      const GpsPointFilter strict = GpsPointFilter(minDistanceM: 50);
      expect(strict.accept(tp(0.0002, 0, sec: 10), tp(0, 0)), isFalse);
    });
  });

  group('StartJourney', () {
    late FakeJourneyRepository repo;

    setUp(() => repo = FakeJourneyRepository());

    test('tạo hành trình đang ghi, id và thời gian UTC', () async {
      final StartJourney uc = StartJourney(
        repo,
        clock: () => DateTime(2026, 10, 5, 8, 5),
        idGenerator: () => 'j1',
      );
      final Journey j = unwrap(await uc(const StartJourneyParams(name: '  Đi Đà Lạt  ')));

      expect(j.id, 'j1');
      expect(j.name, 'Đi Đà Lạt');
      expect(j.isActive, isTrue);
      expect(j.startedAt.isUtc, isTrue);
      expect(repo.active, j);
    });

    test('tên rỗng -> tên mặc định theo giờ địa phương', () async {
      final StartJourney uc = StartJourney(
        repo,
        clock: () => DateTime(2026, 10, 5, 8, 5),
        idGenerator: () => 'j1',
      );
      final Journey j = unwrap(await uc(const StartJourneyParams(name: '  ')));
      expect(j.name, 'Hành trình 05/10 08:05');
    });

    test('đang có hành trình ghi dở -> ValidationFailure, không tạo thêm', () async {
      repo.active = Journey(id: 'old', name: 'Cũ', startedAt: _t0);
      final Failure f =
          unwrapLeft(await StartJourney(repo)(const StartJourneyParams()));
      expect(f, isA<ValidationFailure>());
      expect(repo.active!.id, 'old');
    });
  });

  group('RecordTrackPoint', () {
    late FakeJourneyRepository repo;
    late RecordTrackPoint uc;

    setUp(() {
      repo = FakeJourneyRepository();
      uc = RecordTrackPoint(repo);
    });

    Future<bool> record(TrackPoint p) async =>
        unwrap(await uc(RecordTrackPointParams(journeyId: 'j1', point: p)));

    test('điểm đầu tiên được ghi', () async {
      expect(await record(tp(0, 0)), isTrue);
      expect(repo.track, hasLength(1));
    });

    test('điểm quá gần bị lọc: trả false, không ghi, không lỗi', () async {
      await record(tp(0, 0));
      expect(await record(tp(0.00005, 0, sec: 10)), isFalse);
      expect(repo.track, hasLength(1));
    });

    test('điểm hợp lệ tiếp theo được ghi', () async {
      await record(tp(0, 0));
      expect(await record(tp(0.0002, 0, sec: 10)), isTrue);
      expect(repo.track, hasLength(2));
    });

    test('so sánh với điểm ĐÃ NHẬN gần nhất, không phải điểm vừa bị bỏ', () async {
      await record(tp(0, 0));
      await record(tp(0.00005, 0, sec: 5)); 
      expect(await record(tp(0.0001, 0, sec: 10)), isTrue);
    });
  });

  group('FinishJourney', () {
    late FakeJourneyRepository repo;
    final DateTime end = DateTime.utc(2026, 10, 5, 9);

    setUp(() {
      repo = FakeJourneyRepository()
        ..active = Journey(id: 'j1', name: 'A', startedAt: _t0);
    });

    FinishJourney build() => FinishJourney(repo, clock: () => end);

    test('chưa có điểm nào -> ValidationFailure, không lưu', () async {
      final Failure f = unwrapLeft(
          await build()(const FinishJourneyParams(journeyId: 'j1')));
      expect(f, isA<ValidationFailure>());
      expect(repo.finishCalls, 0);
    });

    test('chỉ 1 điểm -> quá ngắn', () async {
      repo.track.add(tp(0, 0));
      final Failure f = unwrapLeft(
          await build()(const FinishJourneyParams(journeyId: 'j1')));
      expect(f, isA<ValidationFailure>());
    });

    test('tính quãng đường trên điểm thô, đơn giản hóa điểm thẳng hàng', () async {
      for (int i = 0; i < 5; i++) {
        repo.track.add(tp(i * 0.0001, 0, sec: i * 10));
      }
      final Journey j =
          unwrap(await build()(const FinishJourneyParams(journeyId: 'j1')));

      expect(j.distanceM, closeTo(44.48, 0.5));
      expect(j.points, hasLength(2)); 
      expect(j.points.first, repo.finished.single.points.first);
      expect(j.endedAt, end);
      expect(j.isActive, isFalse);
      expect(j.isSynced, isFalse);
    });

    test('điểm có góc rẽ được giữ lại', () async {
      repo.track
        ..add(tp(0, 0))
        ..add(tp(0, 0.001, sec: 100))
        ..add(tp(0.001, 0.001, sec: 200));
      final Journey j =
          unwrap(await build()(const FinishJourneyParams(journeyId: 'j1')));
      expect(j.points, hasLength(3));
    });

    test('id không khớp hành trình đang ghi -> ValidationFailure', () async {
      repo.track
        ..add(tp(0, 0))
        ..add(tp(0.001, 0, sec: 100));
      final Failure f = unwrapLeft(
          await build()(const FinishJourneyParams(journeyId: 'khac')));
      expect(f, isA<ValidationFailure>());
      expect(repo.finishCalls, 0);
    });

    test('không có hành trình đang ghi -> ValidationFailure', () async {
      repo.active = null;
      final Failure f = unwrapLeft(
          await build()(const FinishJourneyParams(journeyId: 'j1')));
      expect(f, isA<ValidationFailure>());
    });

    test('hoàn tất dọn kho điểm đang ghi và bỏ trạng thái active', () async {
      repo.track
        ..add(tp(0, 0))
        ..add(tp(0.001, 0, sec: 100));
      unwrap(await build()(const FinishJourneyParams(journeyId: 'j1')));
      expect(repo.active, isNull);
      expect(repo.track, isEmpty);
    });
  });
}