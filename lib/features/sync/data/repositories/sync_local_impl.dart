import '../../../notes/data/datasources/note_local_data_source.dart';
import '../../../notes/data/models/note_model.dart';
import '../../../notes/data/models/sync_operation_model.dart';
import '../../../notes/domain/entities/note.dart';
import '../../domain/entities/sync_models.dart';
import '../../domain/sync_ports.dart';

class SyncLocalImpl implements SyncLocal {
  SyncLocalImpl(this._notes);

  final NoteLocalDataSource _notes;

  @override
  List<PendingNote> pending() {
    final Map<String, List<dynamic>> keysById = <String, List<dynamic>>{};
    _notes.pendingOperationEntries().forEach((dynamic key, SyncOperationModel op) {
      (keysById[op.noteId] ??= <dynamic>[]).add(key);
    });
    return <PendingNote>[
      for (final MapEntry<String, List<dynamic>> e in keysById.entries)
        PendingNote(
          noteId: e.key,
          note: _notes.getNote(e.key)?.toEntity(),
          opKeys: e.value,
        ),
    ];
  }

  @override
  Note? getNote(String id) => _notes.getNote(id)?.toEntity();

  @override
  Future<void> saveSynced(Note note) =>
      _notes.putNote(NoteModel.fromEntity(note.copyWith(isSynced: true)));

  @override
  Future<void> markSynced(
    String noteId,
    DateTime sentUpdatedAt,
    List<dynamic> opKeys,
  ) async {
    final NoteModel? current = _notes.getNote(noteId);
    if (current != null &&
        current.updatedAtMs == sentUpdatedAt.millisecondsSinceEpoch) {
      await _notes.putNote(
        NoteModel.fromEntity(current.toEntity().copyWith(isSynced: true)),
      );
    }
    await _notes.removeOperations(opKeys);
  }

  @override
  Future<void> dropOperations(Iterable<dynamic> keys) =>
      _notes.removeOperations(keys);

  @override
  Future<void> dropOperationsFor(String noteId) =>
      _notes.removeOperationsFor(noteId);
}