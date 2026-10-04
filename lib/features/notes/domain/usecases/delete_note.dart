import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../repositories/note_repository.dart';

class DeleteNote implements UseCase<Unit, String> {
  const DeleteNote(this._repository);

  final NoteRepository _repository;

  @override
  Future<Either<Failure, Unit>> call(String id) => _repository.deleteNote(id);
}