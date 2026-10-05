import 'package:hive/hive.dart';

import 'models/note_model.dart';
import 'models/note_model_adapter.dart';
import 'models/sync_operation_model.dart';
import 'models/sync_operation_model_adapter.dart';
import 'notes_boxes.dart';
Future<({Box<NoteModel> notes, Box<SyncOperationModel> queue})>
    openNotesBoxes() async {
  if (!Hive.isAdapterRegistered(NotesBoxes.noteTypeId)) {
    Hive.registerAdapter(NoteModelAdapter());
  }
  if (!Hive.isAdapterRegistered(NotesBoxes.syncOperationTypeId)) {
    Hive.registerAdapter(SyncOperationModelAdapter());
  }
  return (
    notes: await Hive.openBox<NoteModel>(NotesBoxes.notes),
    queue: await Hive.openBox<SyncOperationModel>(NotesBoxes.syncQueue),
  );
}