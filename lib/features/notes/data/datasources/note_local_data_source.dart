import 'package:hive/hive.dart';

import '../models/note_model.dart';
import '../models/sync_operation_model.dart';

abstract class NoteLocalDataSource {
  Future<void> putNote(NoteModel note);
  NoteModel? getNote(String id);

  List<NoteModel> getAllNotes();

  Future<void> putNoteWithOperation(NoteModel note, SyncOperationType type);

  List<SyncOperationModel> getPendingOperations();
  Future<void> removeOperation(dynamic key);

  Future<int> reconcileQueue();

  // ---- Dùng cho đồng bộ ----

  /// Thao tác chờ gửi kèm khóa Hive, theo thứ tự tạo.
  Map<dynamic, SyncOperationModel> pendingOperationEntries();
  Future<void> removeOperations(Iterable<dynamic> keys);
  Future<void> removeOperationsFor(String noteId);

  Future<void> clearAll();
}

class NoteLocalDataSourceImpl implements NoteLocalDataSource {
  NoteLocalDataSourceImpl({
    required Box<NoteModel> notesBox,
    required Box<SyncOperationModel> queueBox,
    DateTime Function()? clock,
  })  : _notes = notesBox,
        _queue = queueBox,
        _clock = clock ?? DateTime.now;

  final Box<NoteModel> _notes;
  final Box<SyncOperationModel> _queue;
  final DateTime Function() _clock;

  @override
  Future<void> putNote(NoteModel note) => _notes.put(note.id, note);

  @override
  NoteModel? getNote(String id) => _notes.get(id);

  @override
  List<NoteModel> getAllNotes() => _notes.values.toList();

  @override
  Future<void> putNoteWithOperation(
    NoteModel note,
    SyncOperationType type,
  ) async {
    await _notes.put(note.id, note);
    await _enqueue(note.id, type);
  }

  Future<void> _enqueue(String noteId, SyncOperationType type) {
    return _queue.add(SyncOperationModel(
      noteId: noteId,
      type: type,
      createdAtMs: _clock().toUtc().millisecondsSinceEpoch,
    ));
  }

  @override
  List<SyncOperationModel> getPendingOperations() => _queue.values.toList();

  @override
  Future<void> removeOperation(dynamic key) => _queue.delete(key);

  @override
  Future<int> reconcileQueue() async {
    final Set<String> queued =
        _queue.values.map((SyncOperationModel o) => o.noteId).toSet();
    int added = 0;
    for (final NoteModel n in _notes.values) {
      if (n.isSynced || queued.contains(n.id)) continue;
      await _enqueue(
        n.id,
        n.isDeleted ? SyncOperationType.delete : SyncOperationType.update,
      );
      added++;
    }
    return added;
  }

  @override
  Map<dynamic, SyncOperationModel> pendingOperationEntries() =>
      <dynamic, SyncOperationModel>{
        for (final dynamic k in _queue.keys) k: _queue.get(k)!,
      };

  @override
  Future<void> removeOperations(Iterable<dynamic> keys) =>
      _queue.deleteAll(keys);

  @override
  Future<void> removeOperationsFor(String noteId) {
    final List<dynamic> keys = <dynamic>[
      for (final dynamic k in _queue.keys)
        if (_queue.get(k)?.noteId == noteId) k,
    ];
    return _queue.deleteAll(keys);
  }

  @override
  Future<void> clearAll() async {
    await _queue.clear();
    await _notes.clear();
  }
}