import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/sync/domain/entities/sync_models.dart';
import 'package:smart_travel_journal/features/sync/domain/sync_ports.dart';
import 'package:smart_travel_journal/features/sync/domain/usecases/run_sync.dart';

final DateTime base = DateTime.utc(2026, 10, 14, 1);

Note note(
  String id, {
  int min = 0,
  String title = 'T',
  bool synced = true,
  bool deleted = false,
  List<String> images = const <String>[],
}) =>
    Note(
      id: id,
      title: title,
      category: NoteCategory.cafe,
      position: const LatLng(10.7769, 106.7009),
      imagePaths: images,
      createdAt: base,
      updatedAt: base.add(Duration(minutes: min)),
      isSynced: synced,
      isDeleted: deleted,
    );

class FakeLocal implements SyncLocal {
  final Map<String, Note> notes = <String, Note>{};
  final Map<int, String> ops = <int, String>{};
  int _next = 0;

  int enqueue(Note n) {
    notes[n.id] = n.copyWith(isSynced: false);
    final int key = _next++;
    ops[key] = n.id;
    return key;
  }

  @override
  List<PendingNote> pending() {
    final Map<String, List<dynamic>> byId = <String, List<dynamic>>{};
    ops.forEach((int k, String id) => (byId[id] ??= <dynamic>[]).add(k));
    return <PendingNote>[
      for (final MapEntry<String, List<dynamic>> e in byId.entries)
        PendingNote(noteId: e.key, note: notes[e.key], opKeys: e.value),
    ];
  }

  @override
  Note? getNote(String id) => notes[id];

  @override
  Future<void> saveSynced(Note note) async => notes[note.id] = note.copyWith(isSynced: true);

  @override
  Future<void> markSynced(String noteId, DateTime sent, List<dynamic> keys) async {
    final Note? n = notes[noteId];
    if (n != null && n.updatedAt == sent) notes[noteId] = n.copyWith(isSynced: true);
    for (final dynamic k in keys) {
      ops.remove(k);
    }
  }

  @override
  Future<void> dropOperations(Iterable<dynamic> keys) async {
    for (final dynamic k in keys) {
      ops.remove(k);
    }
  }

  @override
  Future<void> dropOperationsFor(String noteId) async =>
      ops.removeWhere((int _, String id) => id == noteId);
}

class FakeRemote implements SyncRemote {
  final List<List<Note>> pushed = <List<Note>>[];
  Either<Failure, List<PushResultItem>> Function(List<Note> batch)? onPush;

  final List<PullPage> pages = <PullPage>[];
  PullPage Function(int index)? pageBuilder;
  final List<String?> pullCursors = <String?>[];
  Failure? pullFailure;
  int pullFailureFromPage = 0;

  @override
  Future<Either<Failure, List<PushResultItem>>> push(List<Note> notes) async {
    pushed.add(notes);
    return onPush != null
        ? onPush!(notes)
        : Right<Failure, List<PushResultItem>>(<PushResultItem>[
            for (final Note n in notes)
              PushResultItem(noteId: n.id, status: PushStatus.applied),
          ]);
  }

  @override
  Future<Either<Failure, PullPage>> pull({String? cursor, int limit = 200}) async {
    final int i = pullCursors.length;
    pullCursors.add(cursor);
    if (pullFailure != null && i >= pullFailureFromPage) {
      return Left<Failure, PullPage>(pullFailure!);
    }
    if (pageBuilder != null) return Right<Failure, PullPage>(pageBuilder!(i));
    return Right<Failure, PullPage>(
      i < pages.length
          ? pages[i]
          : const PullPage(items: <Note>[], nextCursor: null, hasMore: false),
    );
  }
}

class FakeMeta implements SyncMeta {
  String? cursor;
  DateTime? last;

  @override
  String? readCursor() => cursor;
  @override
  Future<void> saveCursor(String c) async => cursor = c;
  @override
  DateTime? lastSync() => last;
  @override
  Future<void> saveLastSync(DateTime at) async => last = at;
  @override
  Future<void> clear() async {
    cursor = null;
    last = null;
  }
}

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

void main() {
  late FakeLocal local;
  late FakeRemote remote;
  late FakeMeta meta;

  final DateTime now = DateTime.utc(2026, 10, 14, 5);

  setUp(() {
    local = FakeLocal();
    remote = FakeRemote();
    meta = FakeMeta();
  });

  Future<SyncResult> run() async =>
      unwrap(await RunSync(remote, local, meta, clock: () => now)(const NoSyncParams()));

  void serverIgnoresPush() =>
      remote.onPush = (_) => const Right<Failure, List<PushResultItem>>(<PushResultItem>[]);

  void pullPage(List<Note> items, {String cursor = 'c', bool more = false}) =>
      remote.pages.add(PullPage(items: items, nextCursor: cursor, hasMore: more));

  group('đẩy', () {
    test('không có gì: kết quả rỗng, vẫn ghi thời điểm đồng bộ', () async {
      expect(await run(), const SyncResult());
      expect(remote.pushed, isEmpty);
      expect(meta.last, now);
    });

    test('nhiều thao tác của cùng một ghi chú: gửi MỘT lần bản mới nhất, xóa hết thao tác',
        () async {
      local.enqueue(note('a', title: 'Cũ'));
      local.enqueue(note('a', title: 'Mới', min: 5));

      final SyncResult r = await run();

      expect(remote.pushed, hasLength(1));
      expect(remote.pushed.single.map((Note n) => n.title), <String>['Mới']);
      expect(local.ops, isEmpty);
      expect(local.notes['a']!.isSynced, isTrue);
      expect(r.pushed, 1);
    });

    test('chia lô tối đa 50 ghi chú', () async {
      for (int i = 0; i < 120; i++) {
        local.enqueue(note('n$i'));
      }

      final SyncResult r = await run();

      expect(remote.pushed.map((List<Note> b) => b.length), <int>[50, 50, 20]);
      expect(r.pushed, 120);
      expect(local.ops, isEmpty);
    });

    test('máy chủ báo bản của nó mới hơn (stale): bản của máy chủ thắng, ảnh trên máy được giữ',
        () async {
      local.enqueue(note('a', title: 'Của tôi', images: <String>['/anh.jpg']));
      remote.onPush = (_) => Right<Failure, List<PushResultItem>>(<PushResultItem>[
            PushResultItem(
              noteId: 'a',
              status: PushStatus.stale,
              serverNote: note('a', min: 10, title: 'Của máy chủ'),
            ),
          ]);

      final SyncResult r = await run();

      expect(local.notes['a']!.title, 'Của máy chủ');
      expect(local.notes['a']!.isSynced, isTrue);
      expect(local.notes['a']!.imagePaths, <String>['/anh.jpg']);
      expect(local.ops, isEmpty);
      expect(r.stale, 1);
    });

    test('stale nhưng người dùng vừa sửa tiếp lúc đang gửi (bản còn mới hơn): giữ bản của người dùng',
        () async {
      local.enqueue(note('a', title: 'Gửi đi', min: 1));
      remote.onPush = (_) {
        local.enqueue(note('a', title: 'Sửa tiếp', min: 20)); 
        return Right<Failure, List<PushResultItem>>(<PushResultItem>[
          PushResultItem(
            noteId: 'a',
            status: PushStatus.stale,
            serverNote: note('a', min: 10, title: 'Của máy chủ'),
          ),
        ]);
      };

      await run();

      expect(local.notes['a']!.title, 'Sửa tiếp');
      expect(local.notes['a']!.isSynced, isFalse);
      expect(local.ops.length, 1, reason: 'chỉ còn thao tác của lần sửa mới');
    });

    test('đã nhận nhưng người dùng sửa tiếp lúc đang gửi: ghi chú vẫn chưa đồng bộ, thao tác mới còn',
        () async {
      local.enqueue(note('a', title: 'Gửi đi'));
      remote.onPush = (List<Note> batch) {
        local.enqueue(note('a', title: 'Sửa tiếp', min: 20));
        return Right<Failure, List<PushResultItem>>(<PushResultItem>[
          PushResultItem(noteId: 'a', status: PushStatus.applied),
        ]);
      };

      await run();

      expect(local.notes['a']!.isSynced, isFalse);
      expect(local.notes['a']!.title, 'Sửa tiếp');
      expect(local.ops.length, 1);
    });

    test('bị từ chối (id của người khác): ngừng thử lại và được đếm', () async {
      local.enqueue(note('a'));
      remote.onPush = (_) => Right<Failure, List<PushResultItem>>(<PushResultItem>[
            PushResultItem(noteId: 'a', status: PushStatus.rejected),
          ]);

      final SyncResult r = await run();

      expect(r.rejected, 1);
      expect(local.ops, isEmpty);
      expect(local.notes['a']!.isSynced, isTrue);
    });

    test('lỗi khi đẩy: trả lỗi, giữ nguyên hàng đợi, KHÔNG kéo', () async {
      local.enqueue(note('a'));
      remote.onPush = (_) =>
          const Left<Failure, List<PushResultItem>>(NetworkFailure('mất mạng'));

      final Either<Failure, SyncResult> r =
          await RunSync(remote, local, meta, clock: () => now)(const NoSyncParams());

      expect(r.isLeft(), isTrue);
      expect(local.ops, hasLength(1));
      expect(local.notes['a']!.isSynced, isFalse);
      expect(remote.pullCursors, isEmpty);
      expect(meta.last, isNull);
    });

    test('thao tác mồ côi (ghi chú không còn): bị bỏ, không gửi', () async {
      local.ops[0] = 'ma';

      await run();

      expect(local.ops, isEmpty);
      expect(remote.pushed, isEmpty);
    });

    test('máy chủ không trả kết quả cho một ghi chú: giữ nguyên để lượt sau thử lại', () async {
      local.enqueue(note('a'));
      serverIgnoresPush();

      await run();

      expect(local.ops, hasLength(1));
      expect(local.notes['a']!.isSynced, isFalse);
    });
  });

  group('kéo', () {
    test('ghi chú mới được lưu là đã đồng bộ; bản đã xóa của ghi chú chưa biết thì bỏ qua',
        () async {
      pullPage(<Note>[note('n1', title: 'Mới'), note('gone', deleted: true)]);

      final SyncResult r = await run();

      expect(local.notes['n1']!.isSynced, isTrue);
      expect(local.notes.containsKey('gone'), isFalse);
      expect(r.pulled, 1);
    });

    test('lưu con trỏ sau từng trang, dừng khi hết trang, và gửi con trỏ ở lần gọi sau', () async {
      pullPage(<Note>[note('n1')], cursor: 'c1', more: true);
      pullPage(<Note>[note('n2')], cursor: 'c2');

      await run();

      expect(remote.pullCursors, <String?>[null, 'c1']);
      expect(meta.cursor, 'c2');
      expect(local.notes.keys, containsAll(<String>['n1', 'n2']));
    });

    test('bắt đầu từ con trỏ đã lưu', () async {
      meta.cursor = 'da-luu';
      await run();
      expect(remote.pullCursors, <String?>['da-luu']);
    });

    test('lỗi giữa chừng: giữ con trỏ của các trang đã xong, không ghi thời điểm đồng bộ',
        () async {
      pullPage(<Note>[note('n1')], cursor: 'c1', more: true);
      remote.pullFailure = const NetworkFailure('mất mạng');
      remote.pullFailureFromPage = 1;

      final Either<Failure, SyncResult> r =
          await RunSync(remote, local, meta, clock: () => now)(const NoSyncParams());

      expect(r.isLeft(), isTrue);
      expect(meta.cursor, 'c1');
      expect(meta.last, isNull);
      expect(local.notes.containsKey('n1'), isTrue);
    });

    test('máy chủ luôn báo còn trang: dừng ở ${RunSync.maxPullPages} trang và vẫn thành công',
        () async {
      remote.pageBuilder = (int i) =>
          PullPage(items: const <Note>[], nextCursor: 'c$i', hasMore: true);

      await run();

      expect(remote.pullCursors, hasLength(RunSync.maxPullPages));
      expect(meta.cursor, 'c${RunSync.maxPullPages - 1}');
    });
  });

  group('giải quyết xung đột khi kéo (bản sau cùng thắng)', () {
    test('bản đã đồng bộ trên máy cũ hơn: thay bằng bản của máy chủ', () async {
      local.notes['a'] = note('a', min: 1, title: 'Cũ');
      pullPage(<Note>[note('a', min: 5, title: 'Mới')]);

      final SyncResult r = await run();

      expect(local.notes['a']!.title, 'Mới');
      expect(r.pulled, 1);
    });

    test('bản đã đồng bộ trên máy mới hơn: bỏ bản của máy chủ', () async {
      local.notes['a'] = note('a', min: 9, title: 'Máy mới hơn');
      pullPage(<Note>[note('a', min: 5, title: 'Cũ của máy chủ')]);

      final SyncResult r = await run();

      expect(local.notes['a']!.title, 'Máy mới hơn');
      expect(r.pulled, 0);
    });

    test('bản chưa gửi trên máy mới hơn: giữ bản trên máy, thao tác vẫn còn', () async {
      serverIgnoresPush();
      local.enqueue(note('a', min: 9, title: 'Của tôi'));
      pullPage(<Note>[note('a', min: 5, title: 'Của máy chủ')]);

      await run();

      expect(local.notes['a']!.title, 'Của tôi');
      expect(local.notes['a']!.isSynced, isFalse);
      expect(local.ops, hasLength(1));
    });

    test('bản chưa gửi trên máy cũ hơn: bản của máy chủ thắng và thao tác bị bỏ', () async {
      serverIgnoresPush();
      local.enqueue(note('a', min: 1, title: 'Của tôi'));
      pullPage(<Note>[note('a', min: 5, title: 'Của máy chủ')]);

      await run();

      expect(local.notes['a']!.title, 'Của máy chủ');
      expect(local.notes['a']!.isSynced, isTrue);
      expect(local.ops, isEmpty);
    });

    test('bản chưa gửi hòa thời điểm với máy chủ: bản trên máy thắng', () async {
      serverIgnoresPush();
      local.enqueue(note('a', min: 5, title: 'Của tôi'));
      pullPage(<Note>[note('a', min: 5, title: 'Của máy chủ')]);

      await run();

      expect(local.notes['a']!.title, 'Của tôi');
      expect(local.ops, hasLength(1));
    });

    test('máy chủ báo đã xóa một ghi chú đã có: ghi chú trên máy thành bản đã xóa', () async {
      local.notes['a'] = note('a', min: 1);
      pullPage(<Note>[note('a', min: 5, deleted: true)]);

      await run();

      expect(local.notes['a']!.isDeleted, isTrue);
      expect(local.notes['a']!.isSynced, isTrue);
    });

    test('kéo lại chính bản mình vừa gửi: không tính là thay đổi', () async {
      local.notes['a'] = note('a', min: 5, title: 'Giống');
      pullPage(<Note>[note('a', min: 5, title: 'Giống')]);

      expect((await run()).pulled, 0);
    });

    test('bản của máy chủ thay thế nhưng ảnh cục bộ được giữ', () async {
      local.notes['a'] = note('a', min: 1, images: <String>['/a.jpg', '/b.jpg']);
      pullPage(<Note>[note('a', min: 5, title: 'Mới')]);

      await run();

      expect(local.notes['a']!.imagePaths, <String>['/a.jpg', '/b.jpg']);
    });
  });

  test('chạy lại ngay sau khi xong: không còn gì để đẩy, không có thay đổi mới', () async {
    local.enqueue(note('a'));
    await run();
    remote.pushed.clear();

    final SyncResult second = await run();

    expect(remote.pushed, isEmpty);
    expect(second, const SyncResult());
  });
}