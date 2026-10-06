import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/journey.dart';
import '../../domain/entities/track_point.dart';
import '../../domain/repositories/journey_repository.dart';
import '../datasources/journey_local_data_source.dart';
import '../models/journey_model.dart';
import '../models/track_point_model.dart';

class JourneyRepositoryImpl implements JourneyRepository {
  JourneyRepositoryImpl(this._local, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final JourneyLocalDataSource _local;
  final DateTime Function() _clock;

  Future<Either<Failure, T>> _guard<T>(
    String action,
    Future<Either<Failure, T>> Function() body,
  ) async {
    try {
      return await body();
    } on HiveError catch (e) {
      return Left<Failure, T>(CacheFailure('$action: ${e.message}'));
    }
  }
   @override
  Future<Either<Failure, Unit>> discardActive(String journeyId) =>
      _guard('Không hủy được hành trình', () async {
        final Failure? bad = _checkActive(journeyId);
        if (bad != null) return Left<Failure, Unit>(bad);
        await _local.discardActive(journeyId);
        return const Right<Failure, Unit>(unit);
      });
  @override
  Future<Either<Failure, Journey>> start(Journey journey) =>
      _guard('Không bắt đầu được hành trình', () async {
        await _local.startJourney(JourneyModel.fromEntity(journey));
        return Right<Failure, Journey>(journey);
      });

  @override
  Future<Either<Failure, Journey?>> getActiveJourney() =>
      _guard('Không đọc được hành trình đang ghi', () async {
        return Right<Failure, Journey?>(_local.getActiveJourney()?.toEntity());
      });

  Failure? _checkActive(String journeyId) {
    final JourneyModel? active = _local.getActiveJourney();
    if (active == null || active.id != journeyId) {
      return const CacheFailure('Hành trình không còn được ghi');
    }
    return null;
  }

  @override
  Future<Either<Failure, Unit>> appendPoint(String journeyId, TrackPoint point) =>
      _guard('Không ghi được điểm GPS', () async {
        final Failure? bad = _checkActive(journeyId);
        if (bad != null) return Left<Failure, Unit>(bad);
        await _local.appendPoint(TrackPointModel.fromEntity(point));
        return const Right<Failure, Unit>(unit);
      });

  @override
  Future<Either<Failure, TrackPoint?>> lastPoint(String journeyId) =>
      _guard('Không đọc được điểm GPS', () async {
        final Failure? bad = _checkActive(journeyId);
        if (bad != null) return Left<Failure, TrackPoint?>(bad);
        return Right<Failure, TrackPoint?>(_local.lastPoint()?.toEntity());
      });

  @override
  Future<Either<Failure, List<TrackPoint>>> getTrack(String journeyId) =>
      _guard('Không đọc được đường đi', () async {
        final Failure? bad = _checkActive(journeyId);
        if (bad != null) return Left<Failure, List<TrackPoint>>(bad);
        return Right<Failure, List<TrackPoint>>(
          _local.getTrack().map((TrackPointModel m) => m.toEntity()).toList(),
        );
      });

  @override
  Future<Either<Failure, Journey>> finish(Journey finished) =>
      _guard('Không lưu được hành trình', () async {
        final Journey toSave = finished.copyWith(isSynced: false);
        await _local.finishJourney(JourneyModel.fromEntity(toSave));
        return Right<Failure, Journey>(toSave);
      });

  @override
  Future<Either<Failure, List<Journey>>> getJourneys() =>
      _guard('Không đọc được danh sách hành trình', () async {
        final List<Journey> list = _local
            .getAll()
            .where((JourneyModel m) => m.endedAtMs != null && !m.isDeleted)
            .map((JourneyModel m) => m.toEntity())
            .toList()
          ..sort((Journey a, Journey b) => b.startedAt.compareTo(a.startedAt));
        return Right<Failure, List<Journey>>(list);
      });

  @override
  Future<Either<Failure, Unit>> deleteJourney(String id) =>
      _guard('Không xóa được hành trình', () async {
        final JourneyModel? m = _local.getById(id);
        if (m == null || m.isDeleted) {
          return const Left<Failure, Unit>(CacheFailure('Hành trình không tồn tại'));
        }
        if (m.endedAtMs == null) {
          return const Left<Failure, Unit>(
            CacheFailure('Hãy kết thúc hành trình trước khi xóa'),
          );
        }
        await _local.put(JourneyModel(
          id: m.id,
          name: m.name,
          startedAtMs: m.startedAtMs,
          endedAtMs: m.endedAtMs,
          points: m.points,
          distanceM: m.distanceM,
          isSynced: false,
          isDeleted: true,
        ));
        return const Right<Failure, Unit>(unit);
      });
}