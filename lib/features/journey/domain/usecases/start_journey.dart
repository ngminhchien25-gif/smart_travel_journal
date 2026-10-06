import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/either_x.dart';
import '../entities/journey.dart';
import '../repositories/journey_repository.dart';

class StartJourneyParams extends Equatable {
  const StartJourneyParams({this.name});

  final String? name;

  @override
  List<Object?> get props => <Object?>[name];
}

class StartJourney implements UseCase<Journey, StartJourneyParams> {
  StartJourney(
    this._repository, {
    DateTime Function()? clock,
    String Function()? idGenerator,
  })  : _clock = clock ?? DateTime.now,
        _newId = idGenerator ?? (() => const Uuid().v4());

  final JourneyRepository _repository;
  final DateTime Function() _clock;
  final String Function() _newId;

  @override
  Future<Either<Failure, Journey>> call(StartJourneyParams p) async {
    final Either<Failure, Journey?> active = await _repository.getActiveJourney();
    if (active.isLeft()) return Left<Failure, Journey>(active.leftOrNull!);
    if (active.rightOrNull != null) {
      return const Left<Failure, Journey>(
        ValidationFailure('Đang có một hành trình được ghi'),
      );
    }

    final DateTime now = _clock();
    final String trimmed = p.name?.trim() ?? '';
    return _repository.start(Journey(
      id: _newId(),
      name: trimmed.isEmpty ? _defaultName(now) : trimmed,
      startedAt: now.toUtc(),
    ));
  }

  static String _defaultName(DateTime t) {
    final DateTime l = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'Hành trình ${two(l.day)}/${two(l.month)} ${two(l.hour)}:${two(l.minute)}';
  }
}