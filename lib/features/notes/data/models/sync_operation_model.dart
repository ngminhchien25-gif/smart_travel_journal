enum SyncOperationType { create, update, delete }

class SyncOperationModel {
  const SyncOperationModel({
    required this.noteId,
    required this.type,
    required this.createdAtMs,
    this.retryCount = 0,
  });

  final String noteId;
  final SyncOperationType type;
  final int createdAtMs;
  final int retryCount;

  SyncOperationModel withRetry() => SyncOperationModel(
        noteId: noteId,
        type: type,
        createdAtMs: createdAtMs,
        retryCount: retryCount + 1,
      );
}