import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/domain/repositories/note_repository.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/recommendation.dart';
import 'package:smart_travel_journal/features/recommendation/domain/repositories/recommendation_feedback_repository.dart';
import 'package:smart_travel_journal/features/recommendation/domain/usecases/dismiss_recommendation.dart';
import 'package:smart_travel_journal/features/recommendation/domain/usecases/get_recommendations.dart';

class FakeNoteRepository implements NoteRepository {
  final List<Note> store = <Note>[];
  Failure? failure;

  @override
  Future<Either<Failure, List<Note>>> getNotes() async => failure != null
      ? Left<Failure, List<Note>>(failure!)
      : Right<Failure, List<Note>>(List<Note>.of(store));

  @override
  Future<Either<Failure, Note>> createNote(Note note) async =>
      Right<Failure, Note>(note);
  @override
  Future<Either<Failure, Note>> updateNote(Note note) async =>
      Right<Failure, Note>(note);
  @override
  Future<Either<Failure, Unit>> deleteNote(String id) async =>
      const Right<Failure, Unit>(unit);
  @override
  Future<Either<Failure, Note>> getNoteById(String id) async =>
      Right<Failure, Note>(store.firstWhere((Note n) => n.id == id));
}

class FakeFeedbackRepository implements RecommendationFeedbackRepository {
  final Set<String> dismissed = <String>{};
  Failure? failure;
  DateTime? lastSince;
  String? lastDismissedId;
  DateTime? lastDismissedAt;

  @override
  Future<Either<Failure, Unit>> dismiss(String noteId, DateTime at) async {
    lastDismissedId = noteId;
    lastDismissedAt = at;
    return failure != null
        ? Left<Failure, Unit>(failure!)
        : const Right<Failure, Unit>(unit);
  }

  @override
  Future<Either<Failure, Set<String>>> dismissedSince(DateTime since) async {
    lastSince = since;
    return failure != null
        ? Left<Failure, Set<String>>(failure!)
        : Right<Failure, Set<String>>(dismissed);
  }
}

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

Failure unwrapLeft<T>(Either<Failure, T> e) => e.fold<Failure>(
      (Failure f) => f,
      (T v) => fail('Mong đợi Left, nhận Right($v)'),
    );

const LatLng origin = LatLng(10.7769, 106.7009);

Note note(
  String id,
  LatLng pos, {
  NoteCategory category = NoteCategory.cafe,
  int? rating,
}) {
  final DateTime t = DateTime.utc(2026, 10, 5);
  return Note(
    id: id,
    title: 'N$id',
    category: category,
    rating: rating,
    position: pos,
    createdAt: t,
    updatedAt: t,
  );
}

void main() {
  late FakeNoteRepository notes;
  late FakeFeedbackRepository feedback;
  final DateTime fixedNow = DateTime(2026, 10, 5, 8);

  setUp(() {
    notes = FakeNoteRepository();
    feedback = FakeFeedbackRepository();
  });

  GetRecommendations build({DateTime? now}) =>
      GetRecommendations(notes, feedback, clock: () => now ?? fixedNow);

  Future<List<Recommendation>> run({
    double radiusM = 1000,
    int topK = 10,
    DateTime? now,
  }) async =>
      unwrap(await build(now: now)(GetRecommendationsParams(
        origin: origin,
        radiusM: radiusM,
        topK: topK,
      )));

  test('bán kính ngoài [50 m, 50 km] -> ValidationFailure', () async {
    for (final double r in <double>[10, 60000]) {
      final Failure f = unwrapLeft(await build()(
        GetRecommendationsParams(origin: origin, radiusM: r),
      ));
      expect(f, isA<ValidationFailure>());
    }
  });

  test('chưa có ghi chú nào: trả danh sách rỗng', () async {
    expect(await run(), isEmpty);
  });

  test('loại nơi ngoài bán kính, nơi "cảnh báo" và nơi đã bỏ qua', () async {
    notes.store.addAll(<Note>[
      note('near', const LatLng(10.7779, 106.7009)), 
      note('far', const LatLng(10.8269, 106.7009)),
      note('warn', const LatLng(10.7779, 106.7019),
          category: NoteCategory.warning),
      note('dis', const LatLng(10.7789, 106.7009)),
    ]);
    feedback.dismissed.add('dis');

    final List<Recommendation> r = await run();
    expect(r.map((Recommendation x) => x.note.id), <String>['near']);
  });

  test('chỉ hỏi các lần bỏ qua trong 30 ngày gần nhất', () async {
    await run();
    expect(feedback.lastSince, fixedNow.subtract(const Duration(days: 30)));
  });

  test('khung giờ lấy từ đồng hồ được tiêm vào: sáng cà phê, đêm lưu trú', () async {
    notes.store.addAll(<Note>[
      note('cafe', const LatLng(10.7789, 106.7009)),
      note('hotel', const LatLng(10.7749, 106.7009),
          category: NoteCategory.lodging),
    ]);

    final List<Recommendation> am = await run(now: DateTime(2026, 10, 5, 8));
    final List<Recommendation> pm = await run(now: DateTime(2026, 10, 5, 23));

    expect(am.first.note.id, 'cafe');
    expect(pm.first.note.id, 'hotel');
  });

  test('nơi gần hơn xếp trước khi mọi thứ khác bằng nhau', () async {
    notes.store.addAll(<Note>[
      note('far', const LatLng(10.7829, 106.7009)), 
      note('near', const LatLng(10.7779, 106.7009)),
    ]);
    final List<Recommendation> r = await run();
    expect(r.map((Recommendation x) => x.note.id), <String>['near', 'far']);
  });

  test('topK được áp dụng', () async {
    for (int i = 1; i <= 5; i++) {
      notes.store.add(note('n$i', LatLng(10.7769 + 0.0005 * i, 106.7009)));
    }
    expect(await run(topK: 2), hasLength(2));
  });

  test('đánh giá của ghi chú được đưa vào thành phần Sr', () async {
    notes.store.add(note('rated', const LatLng(10.7779, 106.7009), rating: 5));
    expect((await run()).single.breakdown.rating, closeTo(1, 1e-12));
  });

  test('chưa chấm điểm: Sr ở mức trung tính 0,5', () async {
    notes.store.add(note('unrated', const LatLng(10.7779, 106.7009)));
    expect((await run()).single.breakdown.rating, closeTo(0.5, 1e-12));
  });

  test('lỗi đọc ghi chú được chuyển tiếp', () async {
    notes.failure = const CacheFailure('hỏng ghi chú');
    final Failure f = unwrapLeft(await build()(
      const GetRecommendationsParams(origin: origin),
    ));
    expect(f, isA<CacheFailure>());
  });

  test('lỗi đọc phản hồi được chuyển tiếp', () async {
    feedback.failure = const CacheFailure('hỏng phản hồi');
    final Failure f = unwrapLeft(await build()(
      const GetRecommendationsParams(origin: origin),
    ));
    expect(f, isA<CacheFailure>());
  });

  group('DismissRecommendation', () {
    test('ghi id và thời điểm UTC', () async {
      final DismissRecommendation uc =
          DismissRecommendation(feedback, clock: () => DateTime(2026, 10, 5, 8));
      unwrap(await uc('n1'));

      expect(feedback.lastDismissedId, 'n1');
      expect(feedback.lastDismissedAt!.isUtc, isTrue);
    });

    test('lỗi lưu được chuyển tiếp', () async {
      feedback.failure = const CacheFailure('hỏng');
      expect(unwrapLeft(await DismissRecommendation(feedback)('n1')),
          isA<CacheFailure>());
    });
  });
}