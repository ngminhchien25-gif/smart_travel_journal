import 'package:equatable/equatable.dart';

import '../../../notes/domain/entities/note.dart';

class PendingNote extends Equatable {
  const PendingNote({
    required this.noteId,
    required this.note,
    required this.opKeys,
  });

  final String noteId;

  final Note? note;

  final List<dynamic> opKeys;

  @override
  List<Object?> get props => <Object?>[noteId, note, opKeys];
}

enum PushStatus {
  applied,

  stale,

  rejected,
}

class PushResultItem extends Equatable {
  const PushResultItem({
    required this.noteId,
    required this.status,
    this.serverNote,
  });

  final String noteId;
  final PushStatus status;
  final Note? serverNote;

  @override
  List<Object?> get props => <Object?>[noteId, status, serverNote];
}

class PullPage extends Equatable {
  const PullPage({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
  });

  final List<Note> items;
  final String? nextCursor;
  final bool hasMore;

  @override
  List<Object?> get props => <Object?>[items, nextCursor, hasMore];
}

class SyncResult extends Equatable {
  const SyncResult({
    this.pushed = 0,
    this.stale = 0,
    this.rejected = 0,
    this.pulled = 0,
  });

  final int pushed;

  final int stale;
  final int rejected;

  final int pulled;

  @override
  List<Object?> get props => <Object?>[pushed, stale, rejected, pulled];
}