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

const LatLng here = LatLng(10.85, 106.64);

PlaceDistance pd(String id, NoteCategory c, double m) => PlaceDistance(
  place: Place(
    id: id,
    name: 'P$id',
    category: c,
    position: LatLng(here.latitude + m / 111320.0, here.longitude),
    fetchedAt: DateTime.utc(2026, 11, 5),
  ),
  distanceM: m,
);

class FakePlaces extends Fake implements PlaceRepository {
  @override
  Future<Either<Failure, List<PlaceDistance>>> getPlacesNear(
    LatLng origin,
    double radiusM, {
    bool forceRefresh = false,
    bool cacheOnly = false,
  }) async => Right<Failure, List<PlaceDistance>>(<PlaceDistance>[
    pd('cafe', NoteCategory.cafe, 100),
    pd('bank', NoteCategory.other, 50),
    pd('food', NoteCategory.food, 200),
  ]);
}

class FakeNotes extends Fake implements NoteRepository {
  @override
  Future<Either<Failure, List<Note>>> getNotes() async =>
      const Right<Failure, List<Note>>(<Note>[]);
}

class FakeAi implements AiRecommender {
  AiContext? seen;

  @override
  Future<Either<Failure, List<AiPick>>> recommend(AiContext context) async {
    seen = context;
    return const Right<Failure, List<AiPick>>(<AiPick>[
      AiPick(placeId: 'cafe', score: 0.9, reason: 'Gần bạn'),
    ]);
  }
}

class FakeCache implements AiSuggestionCache {
  @override
  Future<Either<Failure, CachedPicks?>> read(String key) async =>
      const Right<Failure, CachedPicks?>(null);

  @override
  Future<Either<Failure, Unit>> write(
    String key,
    DateTime generatedAt,
    List<AiPick> picks,
  ) async => const Right<Failure, Unit>(unit);
}

void main() {
  test('ứng viên gửi cho AI không có nơi thuộc nhóm "khác"', () async {
    final FakeAi ai = FakeAi();
    final GetAiSuggestions useCase = GetAiSuggestions(
      FakePlaces(),
      FakeNotes(),
      ai,
      FakeCache(),
      clock: () => DateTime(2026, 11, 5, 9),
    );

    final result = await useCase(
      const GetAiSuggestionsParams(origin: here, radiusM: 1000),
    );

    expect(result.isRight(), isTrue);
    final List<String> sent = <String>[
      for (final PlaceDistance p in ai.seen!.places) p.place.id,
    ];
    expect(sent, containsAll(<String>['cafe', 'food']));
    expect(sent, isNot(contains('bank')));
  });
}
