import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/note.dart';
import '../note_validator.dart';
import '../repositories/note_repository.dart';

class UpdateNote implements UseCase<Note, Note> {
  UpdateNote(this._repository, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final NoteRepository _repository;
  final DateTime Function() _clock;

  @override
  Future<Either<Failure, Note>> call(Note note) async {
    final Failure? invalid = NoteValidator.validate(
      title: note.title,
      rating: note.rating,
      imagePaths: note.imagePaths,
    );
    if (invalid != null) return Left<Failure, Note>(invalid);
    return _repository.updateNote(note.copyWith(
      title: note.title.trim(),
      updatedAt: _clock().toUtc(),
      isSynced: false,
    ));
  }
}