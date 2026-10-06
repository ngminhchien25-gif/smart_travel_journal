import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/either_x.dart';
import '../entities/track_point.dart';
import '../gps_point_filter.dart';
import '../repositories/journey_repository.dart';

class RecordTrackPointParams extends Equatable {
  const RecordTrackPointParams({required this.journeyId, required this.point});

  final String journeyId;
  final TrackPoint point;

  @override
  List<Object?> get props => <Object?>[journeyId, point];
}

class RecordTrackPoint implements UseCase<bool, RecordTrackPointParams> {
  const RecordTrackPoint(
    this._repository, {
    GpsPointFilter filter = const GpsPointFilter(),
  }) : _filter = filter;

  final JourneyRepository _repository;
  final GpsPointFilter _filter;

  @override
  Future<Either<Failure, bool>> call(RecordTrackPointParams p) async {
    final Either<Failure, TrackPoint?> last =
        await _repository.lastPoint(p.journeyId);
    if (last.isLeft()) return Left<Failure, bool>(last.leftOrNull!);

    if (!_filter.accept(p.point, last.rightOrNull)) {
      return const Right<Failure, bool>(false);
    }

    final Either<Failure, Unit> saved =
        await _repository.appendPoint(p.journeyId, p.point);
    return saved.map((_) => true);
  }
}