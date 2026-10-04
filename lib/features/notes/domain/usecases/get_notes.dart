import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/note.dart';
import '../entities/note_category.dart';
import '../repositories/note_repository.dart';

class GetNotesParams extends Equatable {
  const GetNotesParams({this.category});
  final NoteCategory? category;

  @override
  List<Object?> get props => <Object?>[category];
}

class GetNotes implements UseCase<List<Note>, GetNotesParams> {
  const GetNotes(this._repository);

  final NoteRepository _repository;

  @override
  Future<Either<Failure, List<Note>>> call(GetNotesParams p) async {
    final Either<Failure, List<Note>> result = await _repository.getNotes();
    return result.map((List<Note> notes) => p.category == null
        ? notes
        : notes.where((Note n) => n.category == p.category).toList());
  }
}