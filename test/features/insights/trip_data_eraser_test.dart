// test/features/insights/trip_data_eraser_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/insights/data/hive_trip_archive.dart';
import 'package:smart_travel_journal/features/insights/data/hive_trip_correction_store.dart';
import 'package:smart_travel_journal/features/insights/data/hive_trip_data_eraser.dart';
import 'package:smart_travel_journal/features/insights/data/hive_trip_narrative_store.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_correction.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_data_eraser.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_narrative.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/journey/domain/repositories/journey_repository.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/get_journeys.dart';

class FakeRepo extends Fake implements JourneyRepository {
  Either<Failure, List<Journey>> finished = const Right<Failure, List<Journey>>(
    <Journey>[],
  );
  Either<Failure, Journey?> active = const Right<Failure, Journey?>(null);
  final List<String> deleted = <String>[];
  bool failDelete = false;

  @override
  Future<Either<Failure, List<Journey>>> getJourneys() async => finished;

  @override
  Future<Either<Failure, Journey?>> getActiveJourney() async => active;

  @override
  Future<Either<Failure, Unit>> deleteJourney(String id) async {
    if (failDelete) return const Left<Failure, Unit>(CacheFailure('lỗi'));
    deleted.add(id);
    return const Right<Failure, Unit>(unit);
  }
}

class RecordingEraser implements TripDataEraser {
  Set<String>? liveSeen;

  @override
  Future<void> erase(String journeyId) async {}

  @override
  Future<int> eraseOrphans(Set<String> live) async {
    liveSeen = live;
    return 0;
  }
}

Journey journey(String id) =>
    Journey(id: id, name: id, startedAt: DateTime.utc(2026, 10, 26));

TrackPoint point() => TrackPoint(
  position: const LatLng(10, 106.7),
  accuracyM: 5,
  timestamp: DateTime.utc(2026, 10, 26),
);

void main() {
  group('HiveTripDataEraser (dùng các lớp lưu trữ thật)', () {
    late Directory dir;
    late Box<String> archiveBox;
    late Box<String> correctionBox;
    late Box<String> narrativeBox;
    late HiveTripArchive archive;
    late HiveTripCorrectionStore corrections;
    late HiveTripNarrativeStore narratives;
    late HiveTripDataEraser eraser;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('trip_eraser_test');
      Hive.init(dir.path);
      archiveBox = await Hive.openBox<String>('a');
      correctionBox = await Hive.openBox<String>('c');
      narrativeBox = await Hive.openBox<String>('n');
      archive = HiveTripArchive(archiveBox);
      corrections = HiveTripCorrectionStore(correctionBox);
      narratives = HiveTripNarrativeStore(narrativeBox);
      eraser = HiveTripDataEraser(
        archive: archiveBox,
        corrections: correctionBox,
        narratives: narrativeBox,
      );
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Future<void> fill(String id) async {
      await archive.saveRaw(id, <TrackPoint>[point(), point()]);
      await archive.addLabel(id, 1000, 'walk');
      await corrections.save(id, const TripCorrection(0, 10, 'bus'));
      await narratives.save(
        id,
        const StoredNarrative(
          'fp',
          TripNarrative(title: 't', summary: 's', source: NarrativeSource.ai),
        ),
      );
    }

    bool hasAny(String id) =>
        archive.readRaw(id) != null ||
        archive.readLabels(id).isNotEmpty ||
        corrections.read(id).isNotEmpty ||
        narratives.read(id) != null;

    test(
      'xóa đủ bốn loại dữ liệu của hành trình đó và không đụng hành trình khác',
      () async {
        await fill('j1');
        await fill('j2');

        await eraser.erase('j1');

        expect(hasAny('j1'), isFalse);
        expect(archive.readRaw('j2'), isNotNull);
        expect(archive.readLabels('j2'), isNotEmpty);
        expect(corrections.read('j2'), isNotEmpty);
        expect(narratives.read('j2'), isNotNull);
      },
    );

    test('xóa hành trình chưa có dữ liệu: không lỗi', () async {
      await eraser.erase('khong-co');
    });

    test(
      'dọn mồ côi: bỏ hành trình không còn tồn tại, giữ hành trình còn',
      () async {
        await fill('j1');
        await fill('j2');
        await fill('j3');

        final int removed = await eraser.eraseOrphans(<String>{'j2'});

        expect(removed, 2);
        expect(hasAny('j1'), isFalse);
        expect(hasAny('j3'), isFalse);
        expect(hasAny('j2'), isTrue);
      },
    );

    test(
      'dọn mồ côi: khóa không thuộc dữ liệu hành trình được giữ nguyên',
      () async {
        await archiveBox.put('khac:x', 'giu-lai');

        await eraser.eraseOrphans(<String>{});

        expect(archiveBox.get('khac:x'), 'giu-lai');
      },
    );
  });

  group('purgeOrphanTripData', () {
    late FakeRepo repo;
    late RecordingEraser eraser;

    setUp(() {
      repo = FakeRepo();
      eraser = RecordingEraser();
    });

    Future<int> run() => purgeOrphanTripData(
      getJourneys: GetJourneys(repo),
      getActiveJourney: GetActiveJourney(repo),
      eraser: eraser,
    );

    test('giữ cả hành trình đã kết thúc lẫn hành trình đang ghi', () async {
      repo.finished = Right<Failure, List<Journey>>(<Journey>[
        journey('a'),
        journey('b'),
      ]);
      repo.active = Right<Failure, Journey?>(journey('c'));

      await run();

      expect(eraser.liveSeen, <String>{'a', 'b', 'c'});
    });

    test('đọc danh sách hành trình lỗi: không xóa gì', () async {
      repo.finished = const Left<Failure, List<Journey>>(CacheFailure('lỗi'));

      expect(await run(), 0);
      expect(eraser.liveSeen, isNull);
    });

    test('đọc hành trình đang ghi lỗi: không xóa gì', () async {
      repo.active = const Left<Failure, Journey?>(CacheFailure('lỗi'));

      expect(await run(), 0);
      expect(eraser.liveSeen, isNull);
    });
  });

  group('DeleteJourney dọn dữ liệu kèm theo', () {
    late FakeRepo repo;

    setUp(() => repo = FakeRepo());

    test('xóa thành công: gọi onDeleted với id hành trình', () async {
      final List<String> cleaned = <String>[];

      final Either<Failure, Unit> r = await DeleteJourney(
        repo,
        onDeleted: (String id) async => cleaned.add(id),
      )('j1');

      expect(r.isRight(), isTrue);
      expect(cleaned, <String>['j1']);
    });

    test('xóa thất bại: không dọn dữ liệu', () async {
      repo.failDelete = true;
      final List<String> cleaned = <String>[];

      final Either<Failure, Unit> r = await DeleteJourney(
        repo,
        onDeleted: (String id) async => cleaned.add(id),
      )('j1');

      expect(r.isLeft(), isTrue);
      expect(cleaned, isEmpty);
    });

    test('dọn dữ liệu ném lỗi: việc xóa vẫn thành công', () async {
      final Either<Failure, Unit> r = await DeleteJourney(
        repo,
        onDeleted: (String id) async => throw StateError('ổ đĩa đầy'),
      )('j1');

      expect(r.isRight(), isTrue);
    });

    test('không truyền onDeleted: hoạt động như trước', () async {
      expect((await DeleteJourney(repo)('j1')).isRight(), isTrue);
    });
  });
}
