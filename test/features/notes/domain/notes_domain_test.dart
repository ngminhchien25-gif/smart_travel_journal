import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';
import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_distance.dart';
import 'package:smart_travel_journal/features/notes/domain/note_validator.dart';
import 'package:smart_travel_journal/features/notes/domain/repositories/note_repository.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/create_note.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/delete_note.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/get_notes.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/get_notes_within_radius.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/update_note.dart';

/// Repository giả trong bộ nhớ, ghi lại các lần gọi để kiểm tra use case.
class FakeNoteRepository implements NoteRepository {
  final List<Note> store = <Note>[];
  int createCalls = 0;
  int updateCalls = 0;
  String? deletedId;

  @override
  Future<Either<Failure, Note>> createNote(Note note) async {
    createCalls++;
    store.add(note);
    return Right<Failure, Note>(note);
  }

  @override
  Future<Either<Failure, Note>> updateNote(Note note) async {
    updateCalls++;
    return Right<Failure, Note>(note);
  }

  @override
  Future<Either<Failure, Unit>> deleteNote(String id) async {
    deletedId = id;
    return const Right<Failure, Unit>(unit);
  }

  @override
  Future<Either<Failure, List<Note>>> getNotes() async =>
      Right<Failure, List<Note>>(List<Note>.of(store));

  @override
  Future<Either<Failure, Note>> getNoteById(String id) async =>
      Right<Failure, Note>(store.firstWhere((Note n) => n.id == id));
}

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

Failure unwrapLeft<T>(Either<Failure, T> e) => e.fold<Failure>(
      (Failure f) => f,
      (T v) => fail('Mong đợi Left, nhận Right($v)'),
    );

Note buildNote({
  String id = 'n1',
  String title = 'Quán cà phê',
  NoteCategory category = NoteCategory.cafe,
  LatLng position = const LatLng(10.7769, 106.7009),
}) {
  final DateTime t = DateTime.utc(2026, 10, 4, 6);
  return Note(
    id: id,
    title: title,
    category: category,
    position: position,
    createdAt: t,
    updatedAt: t,
  );
}

void main() {
  group('NoteCategory', () {
    test('fromId trả đúng danh mục', () {
      expect(NoteCategory.fromId('ca_phe'), NoteCategory.cafe);
      expect(NoteCategory.fromId('an_uong'), NoteCategory.food);
    });

    test('id lạ rơi về other thay vì ném lỗi', () {
      expect(NoteCategory.fromId('khong_ton_tai'), NoteCategory.other);
    });

    test('id không trùng nhau', () {
      final Set<String> ids = NoteCategory.values.map((c) => c.id).toSet();
      expect(ids.length, NoteCategory.values.length);
    });
  });

  group('Note', () {
    test('so sánh theo giá trị (Equatable)', () {
      expect(buildNote(), buildNote());
      expect(buildNote(), isNot(buildNote(title: 'Khác')));
    });

    test('copyWith giữ id và createdAt', () {
      final Note n = buildNote();
      final Note c = n.copyWith(title: 'Mới', isSynced: true);
      expect(c.id, n.id);
      expect(c.createdAt, n.createdAt);
      expect(c.title, 'Mới');
      expect(c.isSynced, isTrue);
    });

    test('clearRating / clearContent xóa được giá trị', () {
      final Note n = buildNote().copyWith(rating: 4, content: 'abc');
      expect(n.rating, 4);
      final Note c = n.copyWith(clearRating: true, clearContent: true);
      expect(c.rating, isNull);
      expect(c.content, isNull);
    });

    test('mặc định riêng tư, chưa đồng bộ, chưa xóa', () {
      final Note n = buildNote();
      expect(n.isPublic, isFalse);
      expect(n.isSynced, isFalse);
      expect(n.isDeleted, isFalse);
    });
  });

  group('NoteValidator', () {
    Failure? run({
      String title = 'Hợp lệ',
      int? rating,
      List<String> images = const <String>[],
    }) =>
        NoteValidator.validate(title: title, rating: rating, imagePaths: images);

    test('dữ liệu hợp lệ -> null', () => expect(run(rating: 3), isNull));

    test('tiêu đề rỗng hoặc toàn khoảng trắng -> lỗi', () {
      expect(run(title: ''), isA<ValidationFailure>());
      expect(run(title: '   '), isA<ValidationFailure>());
    });

    test('tiêu đề đúng 120 ký tự hợp lệ, 121 thì lỗi', () {
      expect(run(title: 'a' * 120), isNull);
      expect(run(title: 'a' * 121), isA<ValidationFailure>());
    });

    test('điểm chỉ nhận 1..5', () {
      expect(run(rating: 1), isNull);
      expect(run(rating: 5), isNull);
      expect(run(rating: 0), isA<ValidationFailure>());
      expect(run(rating: 6), isA<ValidationFailure>());
    });

    test('tối đa 5 ảnh', () {
      expect(run(images: List<String>.filled(5, 'a.jpg')), isNull);
      expect(run(images: List<String>.filled(6, 'a.jpg')), isA<ValidationFailure>());
    });
  });

  group('CreateNote', () {
    late FakeNoteRepository repo;
    late CreateNote usecase;
    final DateTime fixedNow = DateTime(2026, 10, 4, 13, 30);

    setUp(() {
      repo = FakeNoteRepository();
      usecase = CreateNote(repo, clock: () => fixedNow, idGenerator: () => 'fixed-id');
    });

    const LatLng pos = LatLng(10.7769, 106.7009);

    test('tạo ghi chú hợp lệ: id, thời gian UTC, cờ mặc định', () async {
      final Note n = unwrap(await usecase(const CreateNoteParams(
        title: '  Phở ngon  ',
        category: NoteCategory.food,
        position: pos,
        rating: 5,
      )));

      expect(n.id, 'fixed-id');
      expect(n.title, 'Phở ngon');
      expect(n.createdAt, fixedNow.toUtc());
      expect(n.updatedAt, n.createdAt);
      expect(n.createdAt.isUtc, isTrue);
      expect(n.isSynced, isFalse);
      expect(n.isPublic, isFalse);
      expect(repo.createCalls, 1);
    });

    test('nội dung rỗng/khoảng trắng được lưu thành null', () async {
      final Note n = unwrap(await usecase(const CreateNoteParams(
        title: 'A',
        category: NoteCategory.other,
        position: pos,
        content: '   ',
      )));
      expect(n.content, isNull);
    });

    test('nội dung được trim', () async {
      final Note n = unwrap(await usecase(const CreateNoteParams(
        title: 'A',
        category: NoteCategory.other,
        position: pos,
        content: '  hay  ',
      )));
      expect(n.content, 'hay');
    });

    test('dữ liệu sai -> Left và KHÔNG gọi repository', () async {
      final Failure f = unwrapLeft(await usecase(const CreateNoteParams(
        title: '',
        category: NoteCategory.other,
        position: pos,
      )));
      expect(f, isA<ValidationFailure>());
      expect(repo.createCalls, 0);
    });

    test('điểm ngoài 1..5 -> Left', () async {
      final Failure f = unwrapLeft(await usecase(const CreateNoteParams(
        title: 'A',
        category: NoteCategory.other,
        position: pos,
        rating: 9,
      )));
      expect(f, isA<ValidationFailure>());
    });
  });

  group('UpdateNote', () {
    test('đóng dấu updatedAt (UTC), đặt isSynced = false, trim tiêu đề', () async {
      final FakeNoteRepository repo = FakeNoteRepository();
      final DateTime now = DateTime(2026, 10, 5, 8);
      final UpdateNote usecase = UpdateNote(repo, clock: () => now);

      final Note old = buildNote().copyWith(isSynced: true);
      final Note n = unwrap(await usecase(old.copyWith(title: '  Mới  ')));

      expect(n.title, 'Mới');
      expect(n.updatedAt, now.toUtc());
      expect(n.updatedAt.isAfter(old.updatedAt), isTrue);
      expect(n.isSynced, isFalse);
      expect(n.createdAt, old.createdAt);
      expect(repo.updateCalls, 1);
    });

    test('dữ liệu sai -> Left, không gọi repository', () async {
      final FakeNoteRepository repo = FakeNoteRepository();
      final Failure f =
          unwrapLeft(await UpdateNote(repo)(buildNote(title: '  ')));
      expect(f, isA<ValidationFailure>());
      expect(repo.updateCalls, 0);
    });
  });

  group('DeleteNote', () {
    test('chuyển id xuống repository', () async {
      final FakeNoteRepository repo = FakeNoteRepository();
      unwrap(await DeleteNote(repo)('abc'));
      expect(repo.deletedId, 'abc');
    });
  });

  group('GetNotes', () {
    late FakeNoteRepository repo;

    setUp(() {
      repo = FakeNoteRepository()
        ..store.addAll(<Note>[
          buildNote(id: '1', category: NoteCategory.cafe),
          buildNote(id: '2', category: NoteCategory.food),
          buildNote(id: '3', category: NoteCategory.cafe),
        ]);
    });

    test('không lọc -> trả tất cả', () async {
      final List<Note> r = unwrap(await GetNotes(repo)(const GetNotesParams()));
      expect(r, hasLength(3));
    });

    test('lọc theo danh mục', () async {
      final List<Note> r = unwrap(await GetNotes(repo)(
        const GetNotesParams(category: NoteCategory.cafe),
      ));
      expect(r.map((Note n) => n.id), <String>['1', '3']);
    });

    test('danh mục không có dữ liệu -> rỗng', () async {
      final List<Note> r = unwrap(await GetNotes(repo)(
        const GetNotesParams(category: NoteCategory.lodging),
      ));
      expect(r, isEmpty);
    });
  });

  group('GetNotesWithinRadius', () {
    const LatLng center = LatLng(10.7769, 106.7009);
    late FakeNoteRepository repo;
    late GetNotesWithinRadius usecase;

    setUp(() {
      repo = FakeNoteRepository()
        ..store.addAll(<Note>[
          // ≈ 111 m về phía bắc
          buildNote(id: 'near', position: const LatLng(10.7779, 106.7009)),
          // ≈ 556 m về phía bắc
          buildNote(
            id: 'mid',
            category: NoteCategory.food,
            position: const LatLng(10.7819, 106.7009),
          ),
          // ≈ 5,5 km
          buildNote(id: 'far', position: const LatLng(10.8269, 106.7009)),
        ]);
      usecase = GetNotesWithinRadius(repo);
    });

    test('lọc đúng theo bán kính và sắp xếp gần -> xa', () async {
      final List<NoteDistance> r = unwrap(await usecase(
        const GetNotesWithinRadiusParams(center: center, radiusM: 1000),
      ));
      expect(r.map((NoteDistance d) => d.note.id), <String>['near', 'mid']);
      expect(r.first.distanceM, closeTo(111, 5));
      expect(r.last.distanceM, closeTo(556, 5));
    });

    test('bán kính lớn hơn lấy thêm điểm xa', () async {
      final List<NoteDistance> r = unwrap(await usecase(
        const GetNotesWithinRadiusParams(center: center, radiusM: 10000),
      ));
      expect(r, hasLength(3));
    });

    test('kết hợp lọc danh mục', () async {
      final List<NoteDistance> r = unwrap(await usecase(
        const GetNotesWithinRadiusParams(
          center: center,
          radiusM: 1000,
          category: NoteCategory.food,
        ),
      ));
      expect(r.map((NoteDistance d) => d.note.id), <String>['mid']);
    });

    test('bán kính < 50 m hoặc > 50 km -> ValidationFailure', () async {
      final Failure low = unwrapLeft(await usecase(
        const GetNotesWithinRadiusParams(center: center, radiusM: 10),
      ));
      final Failure high = unwrapLeft(await usecase(
        const GetNotesWithinRadiusParams(center: center, radiusM: 60000),
      ));
      expect(low, isA<ValidationFailure>());
      expect(high, isA<ValidationFailure>());
    });

    test('biên 50 m và 50 km hợp lệ', () async {
      unwrap(await usecase(
        const GetNotesWithinRadiusParams(center: center, radiusM: 50),
      ));
      unwrap(await usecase(
        const GetNotesWithinRadiusParams(center: center, radiusM: 50000),
      ));
    });
  });
}