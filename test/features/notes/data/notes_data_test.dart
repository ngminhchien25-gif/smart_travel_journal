// test/features/notes/data/notes_data_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/data/datasources/note_local_data_source.dart';
import 'package:smart_travel_journal/features/notes/data/models/note_model.dart';
import 'package:smart_travel_journal/features/notes/data/models/note_model_adapter.dart';
import 'package:smart_travel_journal/features/notes/data/models/sync_operation_model.dart';
import 'package:smart_travel_journal/features/notes/data/models/sync_operation_model_adapter.dart';
import 'package:smart_travel_journal/features/notes/data/notes_boxes.dart';
import 'package:smart_travel_journal/features/notes/data/repositories/note_repository_impl.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

Note buildNote({String id = 'n1', String title = 'Quán cà phê'}) {
  final DateTime t = DateTime.utc(2026, 10, 4, 6);
  return Note(
    id: id,
    title: title,
    content: 'Ngon',
    category: NoteCategory.cafe,
    rating: 4,
    isPublic: true,
    position: const LatLng(10.7769, 106.7009),
    imagePaths: const <String>['a.jpg', 'b.jpg'],
    journeyId: 'j1',
    createdAt: t,
    updatedAt: t,
  );
}

void main() {
  late Directory dir;
  late Box<NoteModel> notesBox;
  late Box<SyncOperationModel> queueBox;
  late NoteLocalDataSourceImpl local;
  late NoteRepositoryImpl repo;

  setUpAll(() {
    Hive
      ..registerAdapter(NoteModelAdapter())
      ..registerAdapter(SyncOperationModelAdapter());
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('notes_hive_test');
    Hive.init(dir.path);
    notesBox = await Hive.openBox<NoteModel>(NotesBoxes.notes);
    queueBox = await Hive.openBox<SyncOperationModel>(NotesBoxes.syncQueue);
    local = NoteLocalDataSourceImpl(notesBox: notesBox, queueBox: queueBox);
    repo = NoteRepositoryImpl(local);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  group('NoteModel', () {
    test('entity -> model -> entity giữ nguyên mọi trường', () {
      final Note n = buildNote();
      expect(NoteModel.fromEntity(n).toEntity(), n);
    });

    test('thời gian luôn là UTC sau khi đọc lại', () {
      expect(NoteModel.fromEntity(buildNote()).toEntity().createdAt.isUtc, isTrue);
    });

    test('categoryId lạ rơi về other', () {
      final NoteModel m = NoteModel.fromEntity(buildNote());
      final NoteModel odd = NoteModel(
        id: m.id, title: m.title, categoryId: 'moi_tu_server',
        latitude: m.latitude, longitude: m.longitude,
        createdAtMs: m.createdAtMs, updatedAtMs: m.updatedAtMs,
      );
      expect(odd.toEntity().category, NoteCategory.other);
    });
  });

  group('Hive adapter', () {
    test('ghi rồi đọc lại sau khi đóng và mở box', () async {
      await notesBox.put('n1', NoteModel.fromEntity(buildNote()));
      await notesBox.close();

      final Box<NoteModel> reopened =
          await Hive.openBox<NoteModel>(NotesBoxes.notes);
      expect(reopened.get('n1')!.toEntity(), buildNote());
    });

    test('trường null (content, rating, journeyId) được giữ null', () async {
      final Note bare = Note(
        id: 'x', title: 'T', category: NoteCategory.other,
        position: const LatLng(1, 2),
        createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026),
      );
      await notesBox.put('x', NoteModel.fromEntity(bare));
      final Note back = notesBox.get('x')!.toEntity();
      expect(back.content, isNull);
      expect(back.rating, isNull);
      expect(back.journeyId, isNull);
      expect(back.imagePaths, isEmpty);
    });
  });

  group('NoteRepositoryImpl', () {
    test('createNote ghi note và thêm 1 thao tác create vào hàng đợi', () async {
      unwrap(await repo.createNote(buildNote()));

      expect(notesBox.get('n1')!.isSynced, isFalse);
      final List<SyncOperationModel> ops = local.getPendingOperations();
      expect(ops, hasLength(1));
      expect(ops.single.noteId, 'n1');
      expect(ops.single.type, SyncOperationType.create);
    });

    test('createNote ép isSynced = false dù đầu vào là true', () async {
      unwrap(await repo.createNote(buildNote().copyWith(isSynced: true)));
      expect(notesBox.get('n1')!.isSynced, isFalse);
    });

    test('updateNote đặt isSynced = false và thêm thao tác update', () async {
      unwrap(await repo.createNote(buildNote()));
      unwrap(await repo.updateNote(buildNote().copyWith(title: 'Mới')));

      expect(notesBox.get('n1')!.title, 'Mới');
      final List<SyncOperationModel> ops = local.getPendingOperations();
      expect(ops.map((o) => o.type),
          <SyncOperationType>[SyncOperationType.create, SyncOperationType.update]);
    });

    test('updateNote ghi chú không tồn tại -> CacheFailure', () async {
      final Either<Failure, Note> r = await repo.updateNote(buildNote(id: 'none'));
      expect(r.isLeft(), isTrue);
    });

    test('deleteNote xóa mềm: vẫn còn trong box, getNotes không thấy', () async {
      unwrap(await repo.createNote(buildNote()));
      unwrap(await repo.deleteNote('n1'));

      expect(notesBox.get('n1')!.isDeleted, isTrue);
      expect(unwrap(await repo.getNotes()), isEmpty);
      expect(local.getPendingOperations().last.type, SyncOperationType.delete);
    });

    test('deleteNote id không tồn tại -> Left', () async {
      expect((await repo.deleteNote('none')).isLeft(), isTrue);
    });

    test('getNoteById ghi chú đã xóa -> Left', () async {
      unwrap(await repo.createNote(buildNote()));
      unwrap(await repo.deleteNote('n1'));
      expect((await repo.getNoteById('n1')).isLeft(), isTrue);
    });

    test('getNotes sắp xếp mới nhất trước', () async {
      final Note old = buildNote(id: 'old');
      final Note recent = Note(
        id: 'new', title: 'N', category: NoteCategory.food,
        position: const LatLng(1, 1),
        createdAt: DateTime.utc(2026, 11), updatedAt: DateTime.utc(2026, 11),
      );
      unwrap(await repo.createNote(old));
      unwrap(await repo.createNote(recent));

      expect(unwrap(await repo.getNotes()).map((Note n) => n.id),
          <String>['new', 'old']);
    });
  });

  group('reconcileQueue', () {
    test('bù thao tác cho note isSynced = false mà thiếu trong hàng đợi', () async {
      await notesBox.put('n1', NoteModel.fromEntity(buildNote()));
      expect(local.getPendingOperations(), isEmpty);

      expect(await local.reconcileQueue(), 1);
      expect(local.getPendingOperations().single.noteId, 'n1');
    });

    test('idempotent: gọi lần hai không thêm trùng', () async {
      await notesBox.put('n1', NoteModel.fromEntity(buildNote()));
      await local.reconcileQueue();
      expect(await local.reconcileQueue(), 0);
      expect(local.getPendingOperations(), hasLength(1));
    });

    test('không động tới note đã đồng bộ', () async {
      await notesBox.put(
          'n1', NoteModel.fromEntity(buildNote().copyWith(isSynced: true)));
      expect(await local.reconcileQueue(), 0);
    });

    test('note xóa mềm thiếu thao tác -> bù delete', () async {
      await notesBox.put(
        'n1',
        NoteModel.fromEntity(buildNote().copyWith(isDeleted: true)),
      );
      await local.reconcileQueue();
      expect(local.getPendingOperations().single.type, SyncOperationType.delete);
    });
  });
}