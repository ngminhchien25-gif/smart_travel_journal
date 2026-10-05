import 'package:equatable/equatable.dart';

import '../../domain/entities/note.dart';
import '../../domain/entities/note_category.dart';

enum NotesStatus { initial, loading, success, failure }

class NotesState extends Equatable {
  const NotesState({
    this.status = NotesStatus.initial,
    this.notes = const <Note>[],
    this.categoryFilter,
    this.errorMessage,
  });

  final NotesStatus status;
  final List<Note> notes;
  final NoteCategory? categoryFilter;
  final String? errorMessage;

  List<Note> get visibleNotes => categoryFilter == null
      ? notes
      : notes.where((Note n) => n.category == categoryFilter).toList();

  NotesState copyWith({
    NotesStatus? status,
    List<Note>? notes,
    NoteCategory? categoryFilter,
    bool clearFilter = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NotesState(
      status: status ?? this.status,
      notes: notes ?? this.notes,
      categoryFilter: clearFilter ? null : (categoryFilter ?? this.categoryFilter),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => <Object?>[status, notes, categoryFilter, errorMessage];
}