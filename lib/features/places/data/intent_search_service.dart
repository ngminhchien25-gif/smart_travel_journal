import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/error/failures.dart';
import '../../notes/domain/entities/note.dart';
import '../../personalization/domain/preference_model.dart';
import '../domain/entities/note_signal.dart';
import '../domain/entities/place.dart';
import '../domain/entities/search_intent.dart';
import '../domain/intent_ranking.dart';
import '../domain/repositories/search_intent_source.dart';

class IntentSearchResult extends Equatable {
  const IntentSearchResult({required this.intent, required this.hits});

  final SearchIntent intent;
  final List<IntentHit> hits;

  @override
  List<Object?> get props => <Object?>[intent, hits];
}

/// Tìm theo ý định: nhờ AI hiểu câu tìm (chỉ gửi câu tìm), rồi chọn và xếp hạng địa điểm trên máy.
class IntentSearchService {
  IntentSearchService({
    required SearchIntentSource source,
    required Iterable<Place> Function() places,
  })  : _source = source,
        _places = places;

  final SearchIntentSource _source;
  final Iterable<Place> Function() _places;

  /// [preferences] (tùy chọn): hồ sơ sở thích dựng trên máy; không gửi đi đâu, chỉ dùng để xếp hạng.
  Future<Either<Failure, IntentSearchResult>> run(
    String query, {
    LatLng? near,
    Iterable<Note> notes = const <Note>[],
    PreferenceModel? preferences,
  }) async {
    final String q = query.split(RegExp(r'\s+')).where((String s) => s.isNotEmpty).join(' ');
    if (q.length < 2) {
      return const Left<Failure, IntentSearchResult>(ValidationFailure('Câu tìm quá ngắn'));
    }
    final Either<Failure, SearchIntent> asked = await _source.fetch(q);
    return asked.map(
      (SearchIntent intent) => IntentSearchResult(
        intent: intent,
        hits: rankByIntent(
          places: _places(),
          intent: intent,
          notes: notes.map(NoteSignal.fromNote),
          near: near,
          preferences: preferences,
        ),
      ),
    );
  }
}
