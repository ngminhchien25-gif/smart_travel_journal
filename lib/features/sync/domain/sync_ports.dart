import 'package:fpdart/fpdart.dart';

import '../../../core/error/failures.dart';
import '../../notes/domain/entities/note.dart';
import 'entities/sync_models.dart';

abstract interface class SyncRemote {
  Future<Either<Failure, List<PushResultItem>>> push(List<Note> notes);
  Future<Either<Failure, PullPage>> pull({String? cursor, int limit = 200});
}

abstract interface class SyncLocal {
  List<PendingNote> pending();

  Note? getNote(String id);

  Future<void> saveSynced(Note note);

  Future<void> markSynced(String noteId, DateTime sentUpdatedAt, List<dynamic> opKeys);

  Future<void> dropOperations(Iterable<dynamic> keys);
  Future<void> dropOperationsFor(String noteId);
}

abstract interface class SyncMeta {
  String? readCursor();
  Future<void> saveCursor(String cursor);
  DateTime? lastSync();
  Future<void> saveLastSync(DateTime at);
  Future<void> clear();
}