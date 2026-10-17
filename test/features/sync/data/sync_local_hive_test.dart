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
import 'package:smart_travel_journal/features/sync/data/datasources/sync_meta_store.dart';
import 'package:smart_travel_journal/features/sync/data/repositories/sync_local_impl.dart';
import 'package:smart_travel_journal/features/sync/data/sync_local_user_data.dart';
import 'package:smart_travel_journal/features/sync/domain/entities/sync_models.dart';

final DateTime t0 = DateTime.utc(2026, 10, 14, 1);

Note note(String id, {int min = 0, String title = 'T'}) => Note(
      id: id,
      title: title,
      category: NoteCategory.cafe,
      position: const LatLng(10.7769, 106.7009),
      createdAt: t0,
      updatedAt: t0.add(Duration(minutes: min)),
    );

void main() {
  late Directory dir;
  late Box<NoteModel> notesBox;
  late Box<SyncOperationModel> queueBox;
  late Box<String> metaBox;
  late NoteLocalDataSourceImpl noteLocal;
  late NoteRepositoryImpl repo;
  late SyncLocalImpl sync;
  late SyncMetaStore meta;

  setUpAll(() {
    Hive
      ..registerAdapter(NoteModelAdapter())
      ..registerAdapter(SyncOperationModelAdapter());
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sync_local_test');
    Hive.init(dir.path);
    notesBox = await Hive.openBox<NoteModel>(NotesBoxes.notes);
    queueBox = await Hive.openBox<SyncOperationModel>(NotesBoxes.syncQueue);
    metaBox = await Hive.openBox<String>('sync_meta_test');
    noteLocal = NoteLocalDataSourceImpl(notesBox: notesBox, queueBox: queueBox);
    repo = NoteRepositoryImpl(noteLocal);
    sync = SyncLocalImpl(noteLocal);
    meta = SyncMetaStore(metaBox);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  Future<void> create(Note n) async {
    final Either<Failure, Note> r = await repo.createNote(n);
    expect(r.isRight(), isTrue);
  }

  Future<void> update(Note n) async {
    final Either<Failure, Note> r = await repo.updateNote(n);
    expect(r.isRight(), isTrue);
  }

  group('pending()', () {
    test('gom các thao tác theo ghi chú, giữ thứ tự thao tác đầu tiên', () async {
      await create(note('a'));
      await create(note('b'));
      await update(note('a', title: 'Sửa', min: 5));

      final List<PendingNote> p = sync.pending();

      expect(p.map((PendingNote x) => x.noteId), <String>['a', 'b']);
      expect(p[0].opKeys, hasLength(2));
      expect(p[1].opKeys, hasLength(1));
      expect(p[0].note!.title, 'Sửa');
    });

    test('hàng đợi rỗng: không có gì chờ', () {
      expect(sync.pending(), isEmpty);
    });
  });

  group('markSynced', () {
    test('ghi chú chưa đổi kể từ bản đã gửi: đánh dấu đã đồng bộ và xóa các thao tác đã gửi',
        () async {
      await create(note('a'));
      final PendingNote p = sync.pending().single;

      await sync.markSynced('a', p.note!.updatedAt, p.opKeys);

      expect(sync.getNote('a')!.isSynced, isTrue);
      expect(sync.pending(), isEmpty);
    });

    test('đã sửa tiếp sau khi gửi: vẫn chưa đồng bộ, chỉ xóa thao tác đã gửi', () async {
      await create(note('a'));
      final PendingNote sent = sync.pending().single;

      await update(note('a', title: 'Sửa sau', min: 5)); // sửa trong lúc đang gửi
      await sync.markSynced('a', sent.note!.updatedAt, sent.opKeys);

      expect(sync.getNote('a')!.isSynced, isFalse);
      expect(sync.getNote('a')!.title, 'Sửa sau');
      expect(sync.pending().single.opKeys, hasLength(1));
    });
  });

  test('saveSynced ghi bản của máy chủ và đánh dấu đã đồng bộ', () async {
    await sync.saveSynced(note('x', title: 'Từ máy chủ'));
    expect(sync.getNote('x')!.title, 'Từ máy chủ');
    expect(sync.getNote('x')!.isSynced, isTrue);
  });

  test('dropOperationsFor chỉ xóa thao tác của đúng ghi chú đó', () async {
    await create(note('a'));
    await create(note('b'));

    await sync.dropOperationsFor('a');

    expect(sync.pending().map((PendingNote p) => p.noteId), <String>['b']);
  });

  test('clearAll xóa mọi ghi chú và hàng đợi', () async {
    await create(note('a'));
    await noteLocal.clearAll();

    expect(notesBox, isEmpty);
    expect(queueBox, isEmpty);
  });

  group('SyncLocalUserData', () {
    test('unsyncedCount đếm số ghi chú (không phải số thao tác)', () async {
      await create(note('a'));
      await update(note('a', title: 'Sửa', min: 5));
      await create(note('b'));

      final SyncLocalUserData data = SyncLocalUserData(noteLocal, meta);
      expect(await data.unsyncedCount(), 2);
    });

    test('wipe xóa ghi chú, hàng đợi và vị trí đồng bộ', () async {
      await create(note('a'));
      await meta.saveCursor('con-tro');
      await meta.saveLastSync(t0);

      await SyncLocalUserData(noteLocal, meta).wipe();

      expect(notesBox, isEmpty);
      expect(queueBox, isEmpty);
      expect(meta.readCursor(), isNull);
      expect(meta.lastSync(), isNull);
    });
  });

  group('SyncMetaStore', () {
    test('con trỏ và thời điểm đồng bộ còn nguyên sau khi đóng và mở lại hộp', () async {
      await meta.saveCursor('c1');
      await meta.saveLastSync(t0);
      await metaBox.close();

      metaBox = await Hive.openBox<String>('sync_meta_test');
      final SyncMetaStore reopened = SyncMetaStore(metaBox);

      expect(reopened.readCursor(), 'c1');
      expect(reopened.lastSync(), t0);
    });

    test('chưa có gì: null', () {
      expect(meta.readCursor(), isNull);
      expect(meta.lastSync(), isNull);
    });
  });
}