import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/domain/repositories/note_repository.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/repositories/ai_recommender.dart';
import 'package:smart_travel_journal/features/places/domain/repositories/ai_suggestion_cache.dart';
import 'package:smart_travel_journal/features/places/domain/repositories/place_repository.dart';
import 'package:smart_travel_journal/features/places/domain/usecases/get_ai_suggestions.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/time_slot.dart';

class FakePlaces implements PlaceRepository {
  List<PlaceDistance> result = <PlaceDistance>[];
  Failure? failure;
  int calls = 0;

  int networkCalls = 0;
  bool? lastForce;

  @override
  Future<Either<Failure, List<PlaceDistance>>> getPlacesNear(
    LatLng origin,
    double radiusM, {
    bool forceRefresh = false,
    bool cacheOnly = false,
  }) async {
    calls++;
    if (!cacheOnly) networkCalls++;
    lastForce = forceRefresh;
    return failure != null
        ? Left<Failure, List<PlaceDistance>>(failure!)
        : Right<Failure, List<PlaceDistance>>(result);
  }
}

class FakeNotes implements NoteRepository {
  final List<Note> store = <Note>[];

  @override
  Future<Either<Failure, List<Note>>> getNotes() async =>
      Right<Failure, List<Note>>(List<Note>.of(store));
  @override
  Future<Either<Failure, Note>> createNote(Note n) async => Right<Failure, Note>(n);
  @override
  Future<Either<Failure, Note>> updateNote(Note n) async => Right<Failure, Note>(n);
  @override
  Future<Either<Failure, Unit>> deleteNote(String id) async =>
      const Right<Failure, Unit>(unit);
  @override
  Future<Either<Failure, Note>> getNoteById(String id) async =>
      Right<Failure, Note>(store.firstWhere((Note n) => n.id == id));
}

class FakeAi implements AiRecommender {
  List<AiPick> Function(AiContext c)? respond;
  Failure? failure;
  int calls = 0;
  AiContext? lastContext;

  @override
  Future<Either<Failure, List<AiPick>>> recommend(AiContext context) async {
    calls++;
    lastContext = context;
    if (failure != null) return Left<Failure, List<AiPick>>(failure!);
    final List<AiPick> picks = respond != null
        ? respond!(context)
        : <AiPick>[
            for (int i = 0; i < context.places.length; i++)
              AiPick(
                placeId: context.places[i].place.id,
                score: 0.9 - i * 0.01,
                reason: 'lý do ${context.places[i].place.id}',
              ),
          ];
    return Right<Failure, List<AiPick>>(picks);
  }
}

class FakeCache implements AiSuggestionCache {
  final Map<String, CachedPicks> store = <String, CachedPicks>{};
  Failure? readFailure;
  Failure? writeFailure;
  int writes = 0;
  String? lastKey;

  @override
  Future<Either<Failure, CachedPicks?>> read(String key) async =>
      readFailure != null
          ? Left<Failure, CachedPicks?>(readFailure!)
          : Right<Failure, CachedPicks?>(store[key]);

  @override
  Future<Either<Failure, Unit>> write(
    String key,
    DateTime generatedAt,
    List<AiPick> picks,
  ) async {
    writes++;
    lastKey = key;
    if (writeFailure != null) return Left<Failure, Unit>(writeFailure!);
    store[key] = CachedPicks(generatedAt: generatedAt, picks: picks);
    return const Right<Failure, Unit>(unit);
  }
}

const LatLng origin = LatLng(10.7769, 106.7009);

LatLng placePos(double dist) => LatLng(10.7769 + dist / 111320, 106.7009);

PlaceDistance pd(String id, double dist, {NoteCategory cat = NoteCategory.cafe}) =>
    PlaceDistance(
      place: Place(
        id: id,
        name: 'P$id',
        category: cat,
        position: placePos(dist),
        fetchedAt: DateTime.utc(2026, 10, 11),
      ),
      distanceM: dist,
    );

Note note(String id, {LatLng? at, int? rating}) {
  final DateTime t = DateTime.utc(2026, 10, 1);
  return Note(
    id: id,
    title: 'N$id',
    category: NoteCategory.cafe,
    rating: rating,
    position: at ?? const LatLng(10.9, 106.9),
    createdAt: t,
    updatedAt: t,
  );
}

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

Failure unwrapLeft<T>(Either<Failure, T> e) => e.fold<Failure>(
      (Failure f) => f,
      (T v) => fail('Mong đợi Left, nhận Right($v)'),
    );

void main() {
  late FakePlaces places;
  late FakeNotes notes;
  late FakeAi ai;
  late FakeCache cache;

  final DateTime clockNow = DateTime(2026, 10, 11, 8);

  setUp(() {
    places = FakePlaces();
    notes = FakeNotes();
    ai = FakeAi();
    cache = FakeCache();
  });

  GetAiSuggestions build() =>
      GetAiSuggestions(places, notes, ai, cache, clock: () => clockNow);

  Future<List<AiSuggestion>> run({
    double radius = 1000,
    int topK = 8,
    bool force = false,
  }) async =>
      unwrap(await build()(GetAiSuggestionsParams(
        origin: origin,
        radiusM: radius,
        topK: topK,
        forceRefresh: force,
      )));

  String keyFor({double radius = 1000}) =>
      GetAiSuggestions.cacheKey(origin, radius, TimeSlot.morning);

  group('kiểm tra đầu vào và dữ liệu rỗng', () {
    test('bán kính ngoài [100 m, 5 km] -> ValidationFailure', () async {
      for (final double r in <double>[50, 6000]) {
        final Failure f = unwrapLeft(await build()(
          GetAiSuggestionsParams(origin: origin, radiusM: r),
        ));
        expect(f, isA<ValidationFailure>());
      }
      expect(places.calls, 0);
    });

    test('không có địa điểm: trả rỗng, không gọi AI, không đụng cache', () async {
      expect(await run(), isEmpty);
      expect(ai.calls, 0);
      expect(cache.writes, 0);
    });

    test('lỗi lấy địa điểm được chuyển tiếp, không gọi AI', () async {
      places.failure = const NetworkFailure('mất mạng');
      final Failure f = unwrapLeft(await build()(
        const GetAiSuggestionsParams(origin: origin),
      ));
      expect(f, isA<NetworkFailure>());
      expect(ai.calls, 0);
    });
  });

  group('lọc ứng viên', () {
    test('loại nơi đã có ghi chú trong 25 m', () async {
      places.result = <PlaceDistance>[pd('p1', 100), pd('p2', 200)];
      notes.store.add(note('n1', at: placePos(110))); // cách p1 ≈ 10 m

      await run();

      expect(ai.lastContext!.places.map((PlaceDistance d) => d.place.id), <String>['p2']);
    });

    test('ghi chú cách xa hơn 25 m thì không loại', () async {
      places.result = <PlaceDistance>[pd('p1', 100)];
      notes.store.add(note('n1', at: placePos(150))); // cách ≈ 50 m

      await run();

      expect(ai.lastContext!.places, hasLength(1));
    });

    test('mọi nơi đều đã có ghi chú: trả rỗng, không gọi AI', () async {
      places.result = <PlaceDistance>[pd('p1', 100)];
      notes.store.add(note('n1', at: placePos(100)));

      expect(await run(), isEmpty);
      expect(ai.calls, 0);
    });

        test('một danh mục: chỉ lấy 15 nơi gần nhất', () async {
      places.result = <PlaceDistance>[
        for (int i = 0; i < 60; i++) pd('p$i', 10.0 + i),
      ];

      await run();

      final List<String> sent =
          ai.lastContext!.places.map((PlaceDistance d) => d.place.id).toList();
      expect(sent, hasLength(15));
      expect(sent.first, 'p0');
      expect(sent.last, 'p14');
    });

    test('nhiều danh mục: loại nào cũng có mặt dù ở xa hơn, sắp theo khoảng cách', () async {
      places.result = <PlaceDistance>[
        for (int i = 0; i < 30; i++) pd('c$i', 10.0 + i), // cà phê ở gần
        for (int i = 0; i < 30; i++) pd('f$i', 500.0 + i, cat: NoteCategory.food),
      ];

      await run();

      final List<PlaceDistance> sent = ai.lastContext!.places;
      expect(sent, hasLength(30));
      expect(sent.where((PlaceDistance d) => d.place.category == NoteCategory.cafe),
          hasLength(15));
      expect(sent.where((PlaceDistance d) => d.place.category == NoteCategory.food),
          hasLength(15));
      final List<double> dist = sent.map((PlaceDistance d) => d.distanceM).toList();
      expect(dist, List<double>.of(dist)..sort());
    });

    test('tổng tối đa 50 nơi, các danh mục được chia đều', () async {
      const List<NoteCategory> cats = <NoteCategory>[
        NoteCategory.cafe,
        NoteCategory.food,
        NoteCategory.sightseeing,
        NoteCategory.lodging,
        NoteCategory.shopping,
      ];
      places.result = <PlaceDistance>[
        for (int c = 0; c < cats.length; c++)
          for (int i = 0; i < 20; i++) pd('${cats[c].id}$i', 10.0 + c * 100 + i, cat: cats[c]),
      ];

      await run();

      final List<PlaceDistance> sent = ai.lastContext!.places;
      expect(sent, hasLength(50));
      for (final NoteCategory c in cats) {
        expect(sent.where((PlaceDistance d) => d.place.category == c), hasLength(10));
      }
    });
  });

  group('ngữ cảnh gửi AI', () {
    test('khung giờ và giờ lấy từ đồng hồ được tiêm vào', () async {
      places.result = <PlaceDistance>[pd('p1', 100)];
      await run();
      expect(ai.lastContext!.slot, TimeSlot.morning);
      expect(ai.lastContext!.hour, 8);
    });

    test('ít hơn 5 ghi chú: không gửi hồ sơ sở thích (khởi đầu lạnh)', () async {
      places.result = <PlaceDistance>[pd('p1', 100)];
      notes.store.addAll(<Note>[for (int i = 0; i < 4; i++) note('n$i', rating: 5)]);

      await run();

      expect(ai.lastContext!.profile, isNull);
    });

    test('từ 5 ghi chú: gửi hồ sơ, danh mục hay dùng nhất = 1', () async {
      places.result = <PlaceDistance>[pd('p1', 100)];
      notes.store.addAll(<Note>[for (int i = 0; i < 5; i++) note('n$i', rating: 5)]);

      await run();

      expect(ai.lastContext!.profile![NoteCategory.cafe], closeTo(1, 1e-12));
      expect(ai.lastContext!.profile!.containsKey(NoteCategory.warning), isFalse);
    });

    test('topK được chuyển cho AI', () async {
      places.result = <PlaceDistance>[pd('p1', 100)];
      await run(topK: 3);
      expect(ai.lastContext!.topK, 3);
    });
  });

  group('xử lý kết quả của AI', () {
    setUp(() => places.result = <PlaceDistance>[
          pd('p1', 100),
          pd('p2', 200),
          pd('p3', 300),
        ]);

    test('bỏ id lạ và id trùng, sắp theo điểm giảm dần', () async {
      ai.respond = (_) => const <AiPick>[
            AiPick(placeId: 'p1', score: 0.4, reason: 'a'),
            AiPick(placeId: 'KHONG-CO', score: 1.0, reason: 'bịa'),
            AiPick(placeId: 'p2', score: 0.9, reason: 'b'),
            AiPick(placeId: 'p2', score: 0.1, reason: 'trùng'),
          ];

      final List<AiSuggestion> r = await run();

      expect(r.map((AiSuggestion s) => s.place.id), <String>['p2', 'p1']);
      expect(r.first.reason, 'b');
    });
        test('best_for và tip của AI được giữ lại và lưu vào cache', () async {
      ai.respond = (_) => const <AiPick>[
            AiPick(placeId: 'p1', score: 0.9, reason: 'a', bestFor: 'nhóm bạn', tip: 'đi sớm'),
          ];

      final List<AiSuggestion> r = await run();

      expect(r.single.bestFor, 'nhóm bạn');
      expect(r.single.tip, 'đi sớm');
      expect(cache.store[keyFor()]!.picks.single.tip, 'đi sớm');
    });
    test('điểm ngoài [0, 1] bị ép về biên', () async {
      ai.respond = (_) => const <AiPick>[
            AiPick(placeId: 'p1', score: 5, reason: 'a'),
            AiPick(placeId: 'p2', score: -2, reason: 'b'),
          ];

      final Map<String, double> byId = <String, double>{
        for (final AiSuggestion s in await run()) s.place.id: s.score,
      };

      expect(byId, <String, double>{'p1': 1.0, 'p2': 0.0});
    });

    test('hòa điểm: nơi gần hơn xếp trước', () async {
      ai.respond = (_) => const <AiPick>[
            AiPick(placeId: 'p3', score: 0.5, reason: 'a'),
            AiPick(placeId: 'p1', score: 0.5, reason: 'b'),
          ];
      expect((await run()).map((AiSuggestion s) => s.place.id), <String>['p1', 'p3']);
    });

    test('topK cắt bớt kết quả trả về', () async {
      expect(await run(topK: 2), hasLength(2));
    });

    test('khoảng cách lấy từ dữ liệu địa điểm, không do AI quyết định', () async {
      final AiSuggestion s = (await run()).firstWhere(
        (AiSuggestion x) => x.place.id == 'p2',
      );
      expect(s.distanceM, 200);
    });

    test('AI trả rỗng: trả rỗng và không lưu cache', () async {
      ai.respond = (_) => const <AiPick>[];
      expect(await run(), isEmpty);
      expect(cache.writes, 0);
    });

    test('AI chỉ trả id lạ: coi như rỗng, không lưu cache', () async {
      ai.respond = (_) => const <AiPick>[AiPick(placeId: 'x', score: 1, reason: 'y')];
      expect(await run(), isEmpty);
      expect(cache.writes, 0);
    });
  });

  group('cache kết quả AI', () {
    setUp(() => places.result = <PlaceDistance>[pd('p1', 100), pd('p2', 200)]);
        test('cache còn hạn: không gọi mạng lấy địa điểm, không gọi AI', () async {
      cache.store[keyFor()] = CachedPicks(
        generatedAt: clockNow.toUtc().subtract(const Duration(hours: 1)),
        picks: const <AiPick>[AiPick(placeId: 'p2', score: 0.8, reason: 'đã lưu')],
      );

      await run();

      expect(places.networkCalls, 0);
      expect(ai.calls, 0);
    });

    test('nơi trong cache nay đã có ghi chú: bỏ nơi đó, hụt cache thì hỏi lại AI', () async {
      cache.store[keyFor()] = CachedPicks(
        generatedAt: clockNow.toUtc().subtract(const Duration(hours: 1)),
        picks: const <AiPick>[AiPick(placeId: 'p2', score: 0.8, reason: 'đã lưu')],
      );
      notes.store.add(note('n1', at: placePos(200))); // trùng p2

      await run();

      expect(ai.calls, 1);
    });

    test('cacheOnly có cache: trả kết quả, không gọi mạng và AI', () async {
      cache.store[keyFor()] = CachedPicks(
        generatedAt: clockNow.toUtc().subtract(const Duration(hours: 1)),
        picks: const <AiPick>[AiPick(placeId: 'p1', score: 0.8, reason: 'đã lưu')],
      );

      final List<AiSuggestion> r = unwrap(await build()(
        const GetAiSuggestionsParams(origin: origin, cacheOnly: true),
      ));

      expect(r.single.place.id, 'p1');
      expect(places.networkCalls, 0);
      expect(ai.calls, 0);
    });

    test('cacheOnly không có cache: trả CacheFailure, không gọi mạng và AI', () async {
      final Failure f = unwrapLeft(await build()(
        const GetAiSuggestionsParams(origin: origin, cacheOnly: true),
      ));

      expect(f, isA<CacheFailure>());
      expect(places.networkCalls, 0);
      expect(ai.calls, 0);
    });

    test('cacheOnly với cache hết hạn: coi như không có', () async {
      cache.store[keyFor()] = CachedPicks(
        generatedAt: clockNow.toUtc().subtract(const Duration(hours: 7)),
        picks: const <AiPick>[AiPick(placeId: 'p1', score: 0.8, reason: 'cũ')],
      );

      final Failure f = unwrapLeft(await build()(
        const GetAiSuggestionsParams(origin: origin, cacheOnly: true),
      ));

      expect(f, isA<CacheFailure>());
    });
    test('thành công: lưu đúng khóa, chỉ các lựa chọn hợp lệ', () async {
      await run();

      expect(cache.writes, 1);
      expect(cache.lastKey, keyFor());
      expect(cache.store[keyFor()]!.picks.map((AiPick p) => p.placeId).toSet(),
          <String>{'p1', 'p2'});
    });

    test('khóa làm tròn 3 chữ số thập phân, gồm bán kính và khung giờ', () {
      expect(
        GetAiSuggestions.cacheKey(origin, 1000, TimeSlot.morning),
        '10.777_106.701_1000_morning',
      );
      expect(
        GetAiSuggestions.cacheKey(const LatLng(10.77712, 106.70094), 1000, TimeSlot.morning),
        '10.777_106.701_1000_morning',
      );
    });

    test('còn hạn: dùng cache, không gọi AI, khoảng cách lấy theo dữ liệu hiện tại',
        () async {
      cache.store[keyFor()] = CachedPicks(
        generatedAt: clockNow.toUtc().subtract(const Duration(hours: 2)),
        picks: const <AiPick>[AiPick(placeId: 'p2', score: 0.8, reason: 'đã lưu')],
      );

      final List<AiSuggestion> r = await run();

      expect(ai.calls, 0);
      expect(r.single.reason, 'đã lưu');
      expect(r.single.distanceM, 200);
    });

    test('quá 6 giờ: gọi lại AI', () async {
      cache.store[keyFor()] = CachedPicks(
        generatedAt: clockNow.toUtc().subtract(const Duration(hours: 7)),
        picks: const <AiPick>[AiPick(placeId: 'p2', score: 0.8, reason: 'cũ')],
      );

      await run();

      expect(ai.calls, 1);
    });

    test('cache trỏ tới nơi không còn trong danh sách ứng viên: coi như hụt cache',
        () async {
      cache.store[keyFor()] = CachedPicks(
        generatedAt: clockNow.toUtc().subtract(const Duration(hours: 1)),
        picks: const <AiPick>[AiPick(placeId: 'da-mat', score: 0.8, reason: 'x')],
      );

      await run();

      expect(ai.calls, 1);
    });

    test('forceRefresh: bỏ qua cache và yêu cầu làm mới cả dữ liệu địa điểm', () async {
      cache.store[keyFor()] = CachedPicks(
        generatedAt: clockNow.toUtc().subtract(const Duration(hours: 1)),
        picks: const <AiPick>[AiPick(placeId: 'p1', score: 0.8, reason: 'cũ')],
      );

      await run(force: true);

      expect(ai.calls, 1);
      expect(places.lastForce, isTrue);
    });

    test('lỗi đọc cache: coi như hụt, vẫn gọi AI và trả kết quả', () async {
      cache.readFailure = const CacheFailure('hỏng');
      expect(await run(), isNotEmpty);
      expect(ai.calls, 1);
    });

    test('lỗi ghi cache: không làm hỏng kết quả', () async {
      cache.writeFailure = const CacheFailure('hỏng');
      expect(await run(), isNotEmpty);
    });
  });

  group('lỗi từ AI', () {
    test('được chuyển tiếp nguyên vẹn và không lưu cache', () async {
      places.result = <PlaceDistance>[pd('p1', 100)];
      ai.failure = const ServerFailure('Dịch vụ AI tạm thời không khả dụng');

      final Failure f = unwrapLeft(await build()(
        const GetAiSuggestionsParams(origin: origin),
      ));

      expect(f, isA<ServerFailure>());
      expect(cache.writes, 0);
    });
  });
}