import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/create_note.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/delete_note.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/get_notes.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/update_note.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_cubit.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_state.dart';

class MockCreateNote extends Mock implements CreateNote {}
class MockGetNotes extends Mock implements GetNotes {}
class MockUpdateNote extends Mock implements UpdateNote {}
class MockDeleteNote extends Mock implements DeleteNote {}

Note note(String id, NoteCategory c) {
  final DateTime t = DateTime.utc(2026, 10, 4);
  return Note(
    id: id, title: 'T$id', category: c,
    position: const LatLng(10.7769, 106.7009), createdAt: t, updatedAt: t,
  );
}

void main() {
  late MockCreateNote create;
  late MockGetNotes get;
  late MockUpdateNote update;
  late MockDeleteNote delete;

  const CreateNoteParams params = CreateNoteParams(
    title: 'A', category: NoteCategory.cafe, position: LatLng(1, 1),
  );

  setUpAll(() {
    registerFallbackValue(const GetNotesParams());
    registerFallbackValue(params);
    registerFallbackValue(note('x', NoteCategory.other));
  });

  setUp(() {
    create = MockCreateNote();
    get = MockGetNotes();
    update = MockUpdateNote();
    delete = MockDeleteNote();
  });

  NotesCubit build() => NotesCubit(
      createNote: create, getNotes: get, updateNote: update, deleteNote: delete);

  blocTest<NotesCubit, NotesState>(
    'load thành công: loading -> success kèm danh sách',
    build: () {
      when(() => get(any())).thenAnswer((_) async =>
          Right<Failure, List<Note>>(<Note>[note('1', NoteCategory.cafe)]));
      return build();
    },
    act: (NotesCubit c) => c.load(),
    expect: () => <Matcher>[
      isA<NotesState>().having((s) => s.status, 'status', NotesStatus.loading),
      isA<NotesState>()
          .having((s) => s.status, 'status', NotesStatus.success)
          .having((s) => s.notes.length, 'notes', 1),
    ],
  );

  blocTest<NotesCubit, NotesState>(
    'load lỗi: chuyển sang failure kèm thông báo',
    build: () {
      when(() => get(any())).thenAnswer((_) async =>
          const Left<Failure, List<Note>>(CacheFailure('hỏng')));
      return build();
    },
    act: (NotesCubit c) => c.load(),
    expect: () => <Matcher>[
      isA<NotesState>().having((s) => s.status, 'status', NotesStatus.loading),
      isA<NotesState>()
          .having((s) => s.status, 'status', NotesStatus.failure)
          .having((s) => s.errorMessage, 'error', 'hỏng'),
    ],
  );

  test('create thành công: trả null và đưa ghi chú mới lên đầu danh sách', () async {
    when(() => create(any())).thenAnswer(
        (_) async => Right<Failure, Note>(note('new', NoteCategory.cafe)));
    final NotesCubit c = build();

    expect(await c.create(params), isNull);
    expect(c.state.notes.single.id, 'new');
    await c.close();
  });

  test('create lỗi hợp lệ: trả thông báo và KHÔNG đổi danh sách', () async {
    when(() => create(any())).thenAnswer((_) async =>
        const Left<Failure, Note>(ValidationFailure('Tiêu đề không được để trống')));
    final NotesCubit c = build();

    expect(await c.create(params), 'Tiêu đề không được để trống');
    expect(c.state.notes, isEmpty);
    await c.close();
  });

  test('delete thành công: gỡ ghi chú khỏi danh sách', () async {
    when(() => get(any())).thenAnswer((_) async => Right<Failure, List<Note>>(
        <Note>[note('1', NoteCategory.cafe), note('2', NoteCategory.food)]));
    when(() => delete(any()))
        .thenAnswer((_) async => const Right<Failure, Unit>(unit));
    final NotesCubit c = build();
    await c.load();

    expect(await c.delete('1'), isNull);
    expect(c.state.notes.map((Note n) => n.id), <String>['2']);
    await c.close();
  });

  test('update thay đúng ghi chú theo id', () async {
    final Note updated = note('1', NoteCategory.cafe).copyWith(title: 'Mới');
    when(() => get(any())).thenAnswer((_) async => Right<Failure, List<Note>>(
        <Note>[note('1', NoteCategory.cafe), note('2', NoteCategory.food)]));
    when(() => update(any()))
        .thenAnswer((_) async => Right<Failure, Note>(updated));
    final NotesCubit c = build();
    await c.load();

    expect(await c.update(updated), isNull);
    expect(c.state.notes.first.title, 'Mới');
    expect(c.state.notes.last.title, 'T2');
    await c.close();
  });

  test('bộ lọc danh mục ảnh hưởng visibleNotes, không đổi notes', () async {
    when(() => get(any())).thenAnswer((_) async => Right<Failure, List<Note>>(
        <Note>[note('1', NoteCategory.cafe), note('2', NoteCategory.food)]));
    final NotesCubit c = build();
    await c.load();

    c.setCategoryFilter(NoteCategory.food);
    expect(c.state.visibleNotes.map((Note n) => n.id), <String>['2']);
    expect(c.state.notes, hasLength(2));

    c.setCategoryFilter(null);
    expect(c.state.visibleNotes, hasLength(2));
    await c.close();
  });
}