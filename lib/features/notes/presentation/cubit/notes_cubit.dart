import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/note.dart';
import '../../domain/entities/note_category.dart';
import '../../domain/usecases/create_note.dart';
import '../../domain/usecases/delete_note.dart';
import '../../domain/usecases/get_notes.dart';
import '../../domain/usecases/update_note.dart';
import 'notes_state.dart';

class NotesCubit extends Cubit<NotesState> {
  NotesCubit({
    required CreateNote createNote,
    required GetNotes getNotes,
    required UpdateNote updateNote,
    required DeleteNote deleteNote,
  })  : _createNote = createNote,
        _getNotes = getNotes,
        _updateNote = updateNote,
        _deleteNote = deleteNote,
        super(const NotesState());

  final CreateNote _createNote;
  final GetNotes _getNotes;
  final UpdateNote _updateNote;
  final DeleteNote _deleteNote;

  Future<void> load() async {
    emit(state.copyWith(status: NotesStatus.loading, clearError: true));
    final result = await _getNotes(const GetNotesParams());
    result.fold(
      (f) => emit(state.copyWith(status: NotesStatus.failure, errorMessage: f.message)),
      (List<Note> notes) =>
          emit(state.copyWith(status: NotesStatus.success, notes: notes)),
    );
  }

  void setCategoryFilter(NoteCategory? category) {
    if (category == state.categoryFilter) return;
    emit(category == null
        ? state.copyWith(clearFilter: true)
        : state.copyWith(categoryFilter: category));
  }

  Future<String?> create(CreateNoteParams params) async {
    final result = await _createNote(params);
    return result.fold<String?>(
      (f) => f.message,
      (Note note) {
        emit(state.copyWith(
          status: NotesStatus.success,
          notes: <Note>[note, ...state.notes],
        ));
        return null;
      },
    );
  }

  Future<String?> update(Note note) async {
    final result = await _updateNote(note);
    return result.fold<String?>(
      (f) => f.message,
      (Note saved) {
        emit(state.copyWith(
          notes: state.notes.map((Note n) => n.id == saved.id ? saved : n).toList(),
        ));
        return null;
      },
    );
  }

  Future<String?> delete(String id) async {
    final result = await _deleteNote(id);
    return result.fold<String?>(
      (f) => f.message,
      (_) {
        emit(state.copyWith(
          notes: state.notes.where((Note n) => n.id != id).toList(),
        ));
        return null;
      },
    );
  }
}