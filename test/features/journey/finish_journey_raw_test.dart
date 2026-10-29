// test/features/journey/finish_journey_raw_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/journey/domain/repositories/journey_repository.dart';
import 'package:smart_travel_journal/features/journey/domain/usecases/finish_journey.dart';

class FakeRepo extends Fake implements JourneyRepository {
  FakeRepo(this.raw);

  final List<TrackPoint> raw;
  Journey? saved;

  @override
  Future<Either<Failure, Journey?>> getActiveJourney() async => Right<Failure, Journey?>(
        Journey(id: 'j1', name: 'n', startedAt: DateTime.utc(2026, 10, 26)),
      );

  @override
  Future<Either<Failure, List<TrackPoint>>> getTrack(String id) async =>
      Right<Failure, List<TrackPoint>>(raw);

  @override
  Future<Either<Failure, Journey>> finish(Journey j) async {
    saved = j;
    return Right<Failure, Journey>(j);
  }
}

// Ba điểm thẳng hàng: sau khi rút gọn chỉ còn hai điểm hai đầu.
List<TrackPoint> straightLine() => <TrackPoint>[
      for (int i = 0; i < 3; i++)
        TrackPoint(
          position: LatLng(10.0 + i * 0.001, 106.7),
          accuracyM: 5,
          timestamp: DateTime.utc(2026, 10, 26, 8, 0, i * 10),
        ),
    ];

void main() {
  test('điểm thô (trước khi rút gọn) được chuyển cho onRawTrack', () async {
    final List<TrackPoint> raw = straightLine();
    final FakeRepo repo = FakeRepo(raw);
    List<TrackPoint>? received;
    String? receivedId;

    final result = await FinishJourney(
      repo,
      clock: () => DateTime.utc(2026, 10, 26, 9),
      onRawTrack: (String id, List<TrackPoint> r) async {
        receivedId = id;
        received = r;
      },
    )(const FinishJourneyParams(journeyId: 'j1'));

    expect(result.isRight(), isTrue);
    expect(receivedId, 'j1');
    expect(received, hasLength(3));
    expect(repo.saved!.points.length, lessThan(3)); // bản lưu đã rút gọn
  });

  test('onRawTrack ném lỗi: vẫn kết thúc hành trình bình thường', () async {
    final FakeRepo repo = FakeRepo(straightLine());

    final result = await FinishJourney(
      repo,
      clock: () => DateTime.utc(2026, 10, 26, 9),
      onRawTrack: (String id, List<TrackPoint> r) async => throw StateError('hỏng'),
    )(const FinishJourneyParams(journeyId: 'j1'));

    expect(result.isRight(), isTrue);
    expect(repo.saved, isNotNull);
  });
}