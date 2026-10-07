import '../../notes/domain/entities/note.dart';
import '../../notes/domain/entities/note_category.dart';
import 'entities/place_candidate.dart';
import 'entities/recommendation.dart';
import 'entities/recommendation_reason.dart';
import 'entities/score_weights.dart';
import 'entities/time_slot.dart';
import 'recommendation_config.dart';

class RecommendationEngine {
  const RecommendationEngine({this.config = const RecommendationConfig()});

  final RecommendationConfig config;

  static const Map<NoteCategory, List<double>> timePrior =
      <NoteCategory, List<double>>{
    NoteCategory.food: <double>[0.6, 1.0, 0.5, 1.0, 0.3],
    NoteCategory.cafe: <double>[1.0, 0.6, 0.9, 0.6, 0.2],
    NoteCategory.sightseeing: <double>[0.8, 0.6, 1.0, 0.6, 0.1],
    NoteCategory.lodging: <double>[0.3, 0.4, 0.6, 0.9, 1.0],
    NoteCategory.shopping: <double>[0.4, 0.6, 0.9, 1.0, 0.1],
    NoteCategory.other: <double>[0.5, 0.5, 0.5, 0.5, 0.5],
  };

  static final List<NoteCategory> recommendableCategories = NoteCategory.values
      .where((NoteCategory c) => c != NoteCategory.warning)
      .toList(growable: false);

  double distanceScore(double distanceM, double radiusM) {
    assert(radiusM > 0);
    final double s = 1 - distanceM / radiusM;
    return s < 0 ? 0 : (s > 1 ? 1 : s);
  }
  Map<NoteCategory, double> categoryAffinity(List<Note> userNotes) {
    final Map<NoteCategory, double> n = <NoteCategory, double>{
      for (final NoteCategory c in recommendableCategories) c: 0,
    };
    for (final Note note in userNotes) {
      if (!n.containsKey(note.category)) continue;
      n[note.category] =
          n[note.category]! + (note.rating ?? config.unratedWeight);
    }

    final double alpha = config.smoothing;
    final double total = n.values.fold<double>(0, (double a, double b) => a + b);
    final double denom = total + alpha * recommendableCategories.length;

    final Map<NoteCategory, double> p = <NoteCategory, double>{
      for (final MapEntry<NoteCategory, double> e in n.entries)
        e.key: (e.value + alpha) / denom,
    };
    final double maxP = p.values.reduce((double a, double b) => a > b ? a : b);
    return <NoteCategory, double>{
      for (final MapEntry<NoteCategory, double> e in p.entries)
        e.key: e.value / maxP,
    };
  }

  double bayesRating({
    required double ratingSum,
    required int ratingCount,
    required double globalAverage,
  }) {
    final int m = config.bayesPriorCount;
    return (m * globalAverage + ratingSum) / (m + ratingCount);
  }

  double globalAverage(List<PlaceCandidate> candidates) {
    double sum = 0;
    int count = 0;
    for (final PlaceCandidate c in candidates) {
      sum += c.ratingSum;
      count += c.ratingCount;
    }
    return count == 0 ? config.neutralRating : sum / count;
  }

  double timeScore(NoteCategory category, TimeSlot slot) =>
      timePrior[category]?[slot.index] ?? 0;

  List<Recommendation> rank({
    required List<PlaceCandidate> candidates,
    required List<Note> userNotes,
    required double radiusM,
    required DateTime now,
    int topK = 10,
  }) {
    if (topK <= 0) return const <Recommendation>[];

    final List<PlaceCandidate> eligible = candidates
        .where((PlaceCandidate c) => c.note.category != NoteCategory.warning)
        .toList();
    if (eligible.isEmpty) return const <Recommendation>[];

    final bool useProfile = userNotes.length >= config.minNotesForProfile;
    final ScoreWeights w =
        useProfile ? config.weights : config.weights.withoutCategory();

    final Map<NoteCategory, double> affinity = categoryAffinity(userNotes);
    final TimeSlot slot = TimeSlot.fromHour(now.hour);
    final double globalAvg = globalAverage(eligible);

    final List<Recommendation> scored = <Recommendation>[
      for (final PlaceCandidate c in eligible)
        _score(c, w, affinity, slot, globalAvg, radiusM, useProfile),
    ];

    scored.sort((Recommendation a, Recommendation b) {
      final int byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final int byDistance = a.distanceM.compareTo(b.distanceM);
      if (byDistance != 0) return byDistance;
      return a.note.id.compareTo(b.note.id);
    });
    return scored.take(topK).toList();
  }

  Recommendation _score(
    PlaceCandidate c,
    ScoreWeights w,
    Map<NoteCategory, double> affinity,
    TimeSlot slot,
    double globalAvg,
    double radiusM,
    bool useProfile,
  ) {
    final double sd = distanceScore(c.distanceM, radiusM);
    final double sc = affinity[c.note.category] ?? 0;
    final double rb = bayesRating(
      ratingSum: c.ratingSum.toDouble(),
      ratingCount: c.ratingCount,
      globalAverage: globalAvg,
    );
    final double sr = ((rb - 1) / 4).clamp(0.0, 1.0).toDouble();
    final double st = timeScore(c.note.category, slot);

    final double total =
        w.distance * sd + w.category * sc + w.rating * sr + w.time * st;

    final List<RecommendationReason> reasons = <RecommendationReason>[
      NearbyReason(c.distanceM),
      if (useProfile && sc >= config.favoriteThreshold)
        FavoriteCategoryReason(c.note.category),
      if (st >= config.goodTimeThreshold) GoodTimeReason(slot),
      if (c.ratingCount > 0 && rb >= config.highRatingThreshold)
        HighlyRatedReason(rb),
    ];

    return Recommendation(
      note: c.note,
      score: total,
      distanceM: c.distanceM,
      breakdown: ScoreBreakdown(
        distance: sd,
        category: sc,
        rating: sr,
        time: st,
        weights: w,
      ),
      reasons: reasons,
    );
  }
}