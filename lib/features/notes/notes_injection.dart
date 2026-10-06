import 'package:get_it/get_it.dart';
import 'data/services/note_image_service_impl.dart';
import 'domain/services/note_image_service.dart';
import 'data/datasources/note_local_data_source.dart';
import 'data/notes_hive_setup.dart';
import 'data/repositories/note_repository_impl.dart';
import 'domain/repositories/note_repository.dart';
import 'domain/usecases/create_note.dart';
import 'domain/usecases/delete_note.dart';
import 'domain/usecases/get_notes.dart';
import 'domain/usecases/get_notes_within_radius.dart';
import 'domain/usecases/update_note.dart';
import 'presentation/cubit/notes_cubit.dart';

Future<void> initNotes(GetIt sl) async {
  final boxes = await openNotesBoxes();

  sl
    ..registerLazySingleton<NoteLocalDataSource>(() => NoteLocalDataSourceImpl(
          notesBox: boxes.notes,
          queueBox: boxes.queue,
        ))
    ..registerLazySingleton<NoteRepository>(() => NoteRepositoryImpl(sl()))
    ..registerLazySingleton(() => CreateNote(sl()))
    ..registerLazySingleton(() => UpdateNote(sl()))
    ..registerLazySingleton(() => DeleteNote(sl()))
    ..registerLazySingleton(() => GetNotes(sl()))
    ..registerLazySingleton(() => GetNotesWithinRadius(sl()))
    ..registerLazySingleton<NoteImageService>(NoteImageServiceImpl.new)
    ..registerFactory(() => NotesCubit(
          createNote: sl(),
          getNotes: sl(),
          updateNote: sl(),
          deleteNote: sl(),
        ));

  await sl<NoteLocalDataSource>().reconcileQueue();
}