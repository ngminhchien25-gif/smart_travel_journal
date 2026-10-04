import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/geo/geo_utils.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/note.dart';
import '../entities/note_category.dart';
import '../entities/note_distance.dart';
import '../repositories/note_repository.dart';

class GetNotesWithinRadiusParams extends Equatable {
  const GetNotesWithinRadiusParams({
    required this.center,
    required this.radiusM,
    this.category,
  });

  final LatLng center;
  final double radiusM;
  final NoteCategory? category;

  @override
  List<Object?> get props => <Object?>[center, radiusM, category];
}

class GetNotesWithinRadius
    implements UseCase<List<NoteDistance>, GetNotesWithinRadiusParams> {
  const GetNotesWithinRadius(this._repository);
  static const double minRadiusM = 50;
  static const double maxRadiusM = 50000;

  final NoteRepository _repository;

  @override
  Future<Either<Failure, List<NoteDistance>>> call(
    GetNotesWithinRadiusParams p,
  ) async {
    if (p.radiusM < minRadiusM || p.radiusM > maxRadiusM) {
      return const Left<Failure, List<NoteDistance>>(
        ValidationFailure('Bán kính phải từ 50 m đến 50 km'),
      );
    }

    final Either<Failure, List<Note>> result = await _repository.getNotes();
    return result.map((List<Note> notes) {
      final Iterable<Note> candidates = p.category == null
          ? notes
          : notes.where((Note n) => n.category == p.category);
      return withinRadius<Note>(
        candidates,
        (Note n) => n.position,
        p.center,
        p.radiusM,
      )
          .map((({Note item, double distanceM}) r) =>
              NoteDistance(note: r.item, distanceM: r.distanceM))
          .toList();
    });
  }
}