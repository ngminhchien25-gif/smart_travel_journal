import 'dart:convert';

import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../../domain/repositories/ai_suggestion_cache.dart';

class AiSuggestionCacheImpl implements AiSuggestionCache {
  AiSuggestionCacheImpl(this._box);

  static const int maxEntries = 50;

  final Box<String> _box;

  @override
  Future<Either<Failure, CachedPicks?>> read(String key) async {
    try {
      final String? raw = _box.get(key);
      if (raw == null) return const Right<Failure, CachedPicks?>(null);
      return Right<Failure, CachedPicks?>(_decode(raw));
    } on HiveError catch (e) {
      return Left<Failure, CachedPicks?>(
        CacheFailure('Không đọc được kết quả AI đã lưu: ${e.message}'),
      );
    }
  }

  @override
  Future<Either<Failure, Unit>> write(
    String key,
    DateTime generatedAt,
    List<AiPick> picks,
  ) async {
    try {
      await _box.put(
        key,
        jsonEncode(<String, dynamic>{
          'generatedAtMs': generatedAt.millisecondsSinceEpoch,
          'picks': <Map<String, dynamic>>[
            for (final AiPick p in picks)
              <String, dynamic>{
                'id': p.placeId,
                'score': p.score,
                'reason': p.reason,
                'best_for': p.bestFor,
                'tip': p.tip,
              },
          ],
        }),
      );
      await _prune();
      return const Right<Failure, Unit>(unit);
    } on HiveError catch (e) {
      return Left<Failure, Unit>(
        CacheFailure('Không lưu được kết quả AI: ${e.message}'),
      );
    }
  }

  CachedPicks? _decode(String raw) {
    try {
      final Map<String, dynamic> m = jsonDecode(raw) as Map<String, dynamic>;
      return CachedPicks(
        generatedAt: DateTime.fromMillisecondsSinceEpoch(
          m['generatedAtMs'] as int,
          isUtc: true,
        ),
        picks: <AiPick>[
          for (final dynamic p in m['picks'] as List<dynamic>)
            AiPick(
              placeId: (p as Map<String, dynamic>)['id'] as String,
              score: (p['score'] as num).toDouble(),
              reason: p['reason'] as String,
              bestFor: p['best_for'] as String?,
              tip: p['tip'] as String?,
            ),
        ],
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> _prune() async {
    if (_box.length <= maxEntries) return;
    final List<MapEntry<dynamic, int>> aged = <MapEntry<dynamic, int>>[
      for (final dynamic k in _box.keys)
        MapEntry<dynamic, int>(
          k,
          _decode(_box.get(k) as String)?.generatedAt.millisecondsSinceEpoch ?? 0,
        ),
    ]..sort((a, b) => a.value.compareTo(b.value));
    final int excess = _box.length - maxEntries;
    await _box.deleteAll(aged.take(excess).map((e) => e.key));
  }
}