import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/geo/geo_utils.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/either_x.dart';
import '../../../notes/domain/entities/note.dart';
import '../../../notes/domain/entities/note_category.dart';
import '../../../notes/domain/repositories/note_repository.dart';
import '../../../personalization/domain/preference_model.dart';
import '../../../recommendation/domain/entities/time_slot.dart';
import '../../../recommendation/domain/recommendation_engine.dart';
import '../entities/ai_suggestion.dart';
import '../entities/place.dart';
import '../repositories/ai_recommender.dart';
import '../repositories/ai_suggestion_cache.dart';
import '../repositories/place_repository.dart';

class GetAiSuggestionsParams extends Equatable {
  const GetAiSuggestionsParams({
    required this.origin,
    this.radiusM = 1000,
    this.topK = 12,
    this.forceRefresh = false,
    this.cacheOnly = false,
  });

  final LatLng origin;
  final double radiusM;
  final int topK;

  final bool forceRefresh;

  final bool cacheOnly;

  @override
  List<Object?> get props => <Object?>[
    origin,
    radiusM,
    topK,
    forceRefresh,
    cacheOnly,
  ];
}

class GetAiSuggestions
    implements UseCase<List<AiSuggestion>, GetAiSuggestionsParams> {
  GetAiSuggestions(
    this._places,
    this._notes,
    this._ai,
    this._cache, {
    RecommendationEngine engine = const RecommendationEngine(),
    DateTime Function()? clock,
    PreferenceModel? Function(List<Note> notes)? preferences,
  }) : _engine = engine,
       _clock = clock ?? DateTime.now,
       _preferences = preferences;

  static const double minRadiusM = 100;
  static const double maxRadiusM = 5000;

  static const Duration cacheTtl = Duration(hours: 6);

  static const int maxCandidates = 50;

  static const int maxPerCategory = 15;

  static const double savedNoteRadiusM = 25;

  final PlaceRepository _places;
  final NoteRepository _notes;
  final AiRecommender _ai;
  final AiSuggestionCache _cache;
  final RecommendationEngine _engine;
  final DateTime Function() _clock;

  /// Dựng hồ sơ sở thích trên máy (ghi chú + lịch sử); tùy chọn. Chỉ mức ưa thích theo nhóm được gửi cho AI.
  final PreferenceModel? Function(List<Note> notes)? _preferences;

  static String cacheKey(LatLng origin, double radiusM, TimeSlot slot) =>
      '${origin.latitude.toStringAsFixed(3)}_'
      '${origin.longitude.toStringAsFixed(3)}_'
      '${radiusM.round()}_${slot.name}';

  @override
  Future<Either<Failure, List<AiSuggestion>>> call(
    GetAiSuggestionsParams p,
  ) async {
    if (p.radiusM < minRadiusM || p.radiusM > maxRadiusM) {
      return const Left<Failure, List<AiSuggestion>>(
        ValidationFailure('Bán kính phải từ 100 m đến 5 km'),
      );
    }

    final DateTime now = _clock().toLocal();
    final DateTime nowUtc = now.toUtc();
    final TimeSlot slot = TimeSlot.fromHour(now.hour);
    final String key = cacheKey(p.origin, p.radiusM, slot);

    final Either<Failure, List<Note>> notesR = await _notes.getNotes();
    if (notesR.isLeft()) {
      return Left<Failure, List<AiSuggestion>>(notesR.leftOrNull!);
    }
    final List<Note> notes = notesR.rightOrNull!;

    if (!p.forceRefresh) {
      final List<AiSuggestion> hit = await _fromCache(p, key, notes, nowUtc);
      if (hit.isNotEmpty) return Right<Failure, List<AiSuggestion>>(hit);
    }
    if (p.cacheOnly) {
      return const Left<Failure, List<AiSuggestion>>(
        CacheFailure('Chưa có gợi ý đã lưu'),
      );
    }

    final Either<Failure, List<PlaceDistance>> placesR = await _places
        .getPlacesNear(p.origin, p.radiusM, forceRefresh: p.forceRefresh);
    if (placesR.isLeft()) {
      return Left<Failure, List<AiSuggestion>>(placesR.leftOrNull!);
    }

    final List<PlaceDistance> candidates = _balanced(
      _unsaved(placesR.rightOrNull!, notes),
    );
    if (candidates.isEmpty) {
      return const Right<Failure, List<AiSuggestion>>(<AiSuggestion>[]);
    }

    final Map<String, PlaceDistance> byId = <String, PlaceDistance>{
      for (final PlaceDistance c in candidates) c.place.id: c,
    };

    final bool useProfile = notes.length >= _engine.config.minNotesForProfile;
    final Either<Failure, List<AiPick>> picksR = await _ai.recommend(
      AiContext(
        slot: slot,
        hour: now.hour,
        profile: _personalProfile(notes) ??
            (useProfile ? _engine.categoryAffinity(notes) : null),
        places: candidates,
        topK: p.topK,
      ),
    );
    if (picksR.isLeft()) {
      return Left<Failure, List<AiSuggestion>>(picksR.leftOrNull!);
    }

    final List<AiSuggestion> suggestions = _join(
      picksR.rightOrNull!,
      byId,
      nowUtc,
    );
    if (suggestions.isEmpty) {
      return const Right<Failure, List<AiSuggestion>>(<AiSuggestion>[]);
    }

    await _cache.write(key, nowUtc, <AiPick>[
      for (final AiSuggestion s in suggestions)
        AiPick(
          placeId: s.place.id,
          score: s.score,
          reason: s.reason,
          bestFor: s.bestFor,
          tip: s.tip,
        ),
    ]);
    return Right<Failure, List<AiSuggestion>>(
      suggestions.take(p.topK).toList(),
    );
  }

  Future<List<AiSuggestion>> _fromCache(
    GetAiSuggestionsParams p,
    String key,
    List<Note> notes,
    DateTime nowUtc,
  ) async {
    final CachedPicks? cached = (await _cache.read(key)).rightOrNull;
    if (cached == null || nowUtc.difference(cached.generatedAt) >= cacheTtl) {
      return const <AiSuggestion>[];
    }

    final List<PlaceDistance>? local = (await _places.getPlacesNear(
      p.origin,
      p.radiusM,
      cacheOnly: true,
    )).rightOrNull;
    if (local == null) return const <AiSuggestion>[];

    final Map<String, PlaceDistance> byId = <String, PlaceDistance>{
      for (final PlaceDistance pd in _unsaved(local, notes)) pd.place.id: pd,
    };
    return _join(cached.picks, byId, cached.generatedAt).take(p.topK).toList();
  }

  /// Mức ưa thích theo nhóm từ hồ sơ cá nhân hóa; null nếu chưa có hồ sơ (khi đó dùng cách cũ).
  /// Không gửi tên hay mã địa điểm đã ghé.
  Map<NoteCategory, double>? _personalProfile(List<Note> notes) {
    try {
      final PreferenceModel? model = _preferences?.call(notes);
      if (model == null || model.isEmpty || model is! CategoryProfile) return null;
      final Map<NoteCategory, double> levels = (model as CategoryProfile).categoryLevels;
      return levels.isEmpty ? null : levels;
    } on Object {
      return null;
    }
  }

  List<PlaceDistance> _unsaved(List<PlaceDistance> places, List<Note> notes) =>
      places
          .where(
            (PlaceDistance pd) =>
                pd.place.category != NoteCategory.other &&
                !_alreadySaved(pd.place, notes),
          )
          .toList();

  bool _alreadySaved(Place place, List<Note> notes) => notes.any(
    (Note n) => haversineM(n.position, place.position) <= savedNoteRadiusM,
  );

  List<PlaceDistance> _balanced(List<PlaceDistance> places) {
    final List<PlaceDistance> nearestFirst = List<PlaceDistance>.of(places)
      ..sort(
        (PlaceDistance a, PlaceDistance b) =>
            a.distanceM.compareTo(b.distanceM),
      );

    final Map<NoteCategory, List<PlaceDistance>> buckets =
        <NoteCategory, List<PlaceDistance>>{};
    for (final PlaceDistance pd in nearestFirst) {
      final List<PlaceDistance> bucket = buckets.putIfAbsent(
        pd.place.category,
        () => <PlaceDistance>[],
      );
      if (bucket.length < maxPerCategory) bucket.add(pd);
    }

    final List<PlaceDistance> out = <PlaceDistance>[];
    for (int round = 0; out.length < maxCandidates; round++) {
      bool added = false;
      for (final List<PlaceDistance> bucket in buckets.values) {
        if (round < bucket.length && out.length < maxCandidates) {
          out.add(bucket[round]);
          added = true;
        }
      }
      if (!added) break;
    }
    return out..sort(
      (PlaceDistance a, PlaceDistance b) => a.distanceM.compareTo(b.distanceM),
    );
  }

  List<AiSuggestion> _join(
    List<AiPick> picks,
    Map<String, PlaceDistance> byId,
    DateTime generatedAt,
  ) {
    final Set<String> seen = <String>{};
    final List<AiSuggestion> out = <AiSuggestion>[];
    for (final AiPick pick in picks) {
      final PlaceDistance? pd = byId[pick.placeId];
      if (pd == null || !seen.add(pick.placeId)) continue;
      out.add(
        AiSuggestion(
          place: pd.place,
          distanceM: pd.distanceM,
          score: pick.score.clamp(0.0, 1.0).toDouble(),
          reason: pick.reason,
          generatedAt: generatedAt,
          bestFor: pick.bestFor,
          tip: pick.tip,
        ),
      );
    }
    out.sort((AiSuggestion a, AiSuggestion b) {
      final int byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final int byDistance = a.distanceM.compareTo(b.distanceM);
      if (byDistance != 0) return byDistance;
      return a.place.id.compareTo(b.place.id);
    });
    return out;
  }
}
