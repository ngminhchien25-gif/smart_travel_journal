import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/either_x.dart';
import '../../../notes/domain/entities/note.dart';
import '../entities/sync_models.dart';
import '../sync_ports.dart';

class NoSyncParams extends Equatable {
  const NoSyncParams();

  @override
  List<Object?> get props => <Object?>[];
}

class RunSync implements UseCase<SyncResult, NoSyncParams> {
  RunSync(
    this._remote,
    this._local,
    this._meta, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const int pushBatchSize = 50;
  static const int pullPageSize = 200;

  static const int maxPullPages = 50;

  final SyncRemote _remote;
  final SyncLocal _local;
  final SyncMeta _meta;
  final DateTime Function() _clock;

  @override
  Future<Either<Failure, SyncResult>> call(NoSyncParams _) async {
    int pushed = 0;
    int stale = 0;
    int rejected = 0;
    int pulled = 0;

    // ---- 1. Đẩy ----
    final List<PendingNote> sendable = <PendingNote>[];
    for (final PendingNote p in _local.pending()) {
      if (p.note == null) {
        await _local.dropOperations(p.opKeys); 
        continue;
      }
      sendable.add(p);
    }

    for (int i = 0; i < sendable.length; i += pushBatchSize) {
      final List<PendingNote> chunk =
          sendable.sublist(i, math.min(i + pushBatchSize, sendable.length));
      final Either<Failure, List<PushResultItem>> r = await _remote.push(
        <Note>[for (final PendingNote p in chunk) p.note!],
      );
      final List<PushResultItem>? items = r.rightOrNull;
      if (items == null) return Left<Failure, SyncResult>(r.leftOrNull!);

      final Map<String, PushResultItem> byId = <String, PushResultItem>{
        for (final PushResultItem it in items) it.noteId: it,
      };
      for (final PendingNote p in chunk) {
        final PushResultItem? item = byId[p.noteId];
        if (item == null) continue; 

        switch (item.status) {
          case PushStatus.applied:
            await _local.markSynced(p.noteId, p.note!.updatedAt, p.opKeys);
            pushed++;
          case PushStatus.stale:
            final Note? server = item.serverNote;
            if (server == null) continue;
            await _applyIncoming(server);
            await _local.dropOperations(p.opKeys);
            stale++;
          case PushStatus.rejected:
            await _local.markSynced(p.noteId, p.note!.updatedAt, p.opKeys);
            rejected++;
        }
      }
    }

    // ---- 2. Kéo ----
    String? cursor = _meta.readCursor();
    for (int page = 0; page < maxPullPages; page++) {
      final Either<Failure, PullPage> r =
          await _remote.pull(cursor: cursor, limit: pullPageSize);
      final PullPage? data = r.rightOrNull;
      if (data == null) return Left<Failure, SyncResult>(r.leftOrNull!);

      for (final Note n in data.items) {
        if (await _applyIncoming(n)) pulled++;
      }
      if (data.nextCursor != null) {
        cursor = data.nextCursor;
        await _meta.saveCursor(cursor!);
      }
      if (!data.hasMore) break;
    }

    await _meta.saveLastSync(_clock().toUtc());
    return Right<Failure, SyncResult>(SyncResult(
      pushed: pushed,
      stale: stale,
      rejected: rejected,
      pulled: pulled,
    ));
  }

  Future<bool> _applyIncoming(Note server) async {
    final Note? local = _local.getNote(server.id);

    if (local == null) {
      if (server.isDeleted) return false;
      await _local.saveSynced(server);
      return true;
    }

    final bool pending = !local.isSynced;
    final bool serverWins = pending
        ? server.updatedAt.isAfter(local.updatedAt) 
        : !server.updatedAt.isBefore(local.updatedAt);
    if (!serverWins) return false;

    final Note merged =
        server.copyWith(imagePaths: local.imagePaths, isSynced: true);
    if (merged == local) return false;

    await _local.saveSynced(merged);
    if (pending) await _local.dropOperationsFor(local.id);
    return true;
  }
}