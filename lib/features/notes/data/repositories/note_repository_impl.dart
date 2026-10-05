import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/note.dart';
import '../../domain/repositories/note_repository.dart';
import '../datasources/note_local_data_source.dart';
import '../models/note_model.dart';
import '../models/sync_operation_model.dart';

class NoteRepositoryImpl implements NoteRepository {
  NoteRepositoryImpl(this._local);

  final NoteLocalDataSource _local;

  @override
  Future<Either<Failure, Note>> createNote(Note note) async {
    try {
      final Note toSave = note.copyWith(isSynced: false, isDeleted: false);
      await _local.putNoteWithOperation(
        NoteModel.fromEntity(toSave),
        SyncOperationType.create,
      );
      return Right<Failure, Note>(toSave);
    } on HiveError catch (e) {
      return Left<Failure, Note>(CacheFailure('Không lưu được ghi chú: ${e.message}'));
    }
  }

  @override
  Future<Either<Failure, Note>> updateNote(Note note) async {
    try {
      final NoteModel? existing = _local.getNote(note.id);
      if (existing == null || existing.isDeleted) {
        return const Left<Failure, Note>(CacheFailure('Ghi chú không tồn tại'));
      }
      final Note toSave = note.copyWith(isSynced: false);
      await _local.putNoteWithOperation(
        NoteModel.fromEntity(toSave),
        SyncOperationType.update,
      );
      return Right<Failure, Note>(toSave);
    } on HiveError catch (e) {
      return Left<Failure, Note>(CacheFailure('Không cập nhật được ghi chú: ${e.message}'));
    }
  }

  @override
  Future<Either<Failure, Unit>> deleteNote(String id) async {
    try {
      final NoteModel? existing = _local.getNote(id);
      if (existing == null) {
        return const Left<Failure, Unit>(CacheFailure('Ghi chú không tồn tại'));
      }
      final Note tombstone = existing.toEntity().copyWith(
            isDeleted: true,
            isSynced: false,
            updatedAt: DateTime.now().toUtc(),
          );
      await _local.putNoteWithOperation(
        NoteModel.fromEntity(tombstone),
        SyncOperationType.delete,
      );
      return const Right<Failure, Unit>(unit);
    } on HiveError catch (e) {
      return Left<Failure, Unit>(CacheFailure('Không xóa được ghi chú: ${e.message}'));
    }
  }

  @override
  Future<Either<Failure, List<Note>>> getNotes() async {
    try {
      final List<Note> notes = _local
          .getAllNotes()
          .where((NoteModel m) => !m.isDeleted)
          .map((NoteModel m) => m.toEntity())
          .toList()
        ..sort((Note a, Note b) => b.createdAt.compareTo(a.createdAt));
      return Right<Failure, List<Note>>(notes);
    } on HiveError catch (e) {
      return Left<Failure, List<Note>>(CacheFailure('Không đọc được ghi chú: ${e.message}'));
    }
  }

  @override
  Future<Either<Failure, Note>> getNoteById(String id) async {
    final NoteModel? m = _local.getNote(id);
    if (m == null || m.isDeleted) {
      return const Left<Failure, Note>(CacheFailure('Ghi chú không tồn tại'));
    }
    return Right<Failure, Note>(m.toEntity());
  }
}