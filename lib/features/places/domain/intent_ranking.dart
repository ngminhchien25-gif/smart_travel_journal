import 'package:latlong2/latlong.dart';

import '../../../core/geo/geo_utils.dart';
import '../../notes/domain/entities/note_category.dart';
import 'entities/note_signal.dart';
import 'entities/place.dart';
import 'entities/search_intent.dart';
import 'place_search_index.dart' show foldVietnamese;

/// Chỉ xét địa điểm trong bán kính này quanh người dùng.
const double kIntentRadiusM = 3000;
const int kMaxIntentResults = 30;

/// Ghi chú nằm trong khoảng này quanh một địa điểm được coi là ghi chú về địa điểm đó.
const double kNoteMatchRadiusM = 60;

/// Sở thích theo nhóm, 0..1 so với nhóm được ghi chú nhiều nhất. Mỗi ghi chú tính theo điểm đã chấm (mặc định 3).
Map<NoteCategory, double> categoryPreferences(Iterable<NoteSignal> notes) {
  final Map<NoteCategory, double> sums = <NoteCategory, double>{};
  for (final NoteSignal n in notes) {
    if (n.isDeleted) continue;
    sums[n.category] = (sums[n.category] ?? 0.0) + (n.rating ?? 3).toDouble();
  }
  if (sums.isEmpty) return const <NoteCategory, double>{};
  final double max = sums.values.reduce((double a, double b) => a > b ? a : b);
  return <NoteCategory, double>{
    for (final MapEntry<NoteCategory, double> e in sums.entries) e.key: e.value / max,
  };
}

/// Điểm cao nhất người dùng đã chấm cho một ghi chú ngay tại [place]; null nếu chưa có.
int? ratingNear(Place place, Iterable<NoteSignal> notes) {
  int? best;
  for (final NoteSignal n in notes) {
    if (n.isDeleted) continue;
    final int? r = n.rating;
    if (r == null) continue;
    if (haversineM(place.position, n.position) > kNoteMatchRadiusM) continue;
    if (best == null || r > best) best = r;
  }
  return best;
}

class _Scored {
  const _Scored(this.hit, this.keywordMatch);

  final IntentHit hit;
  final bool keywordMatch;
}

/// Chọn và xếp hạng địa điểm theo ý định, hoàn toàn trên máy:
/// - chỉ lấy địa điểm thuộc nhóm AI hiểu, trong [radiusM] quanh [near] (không biết vị trí thì không lọc xa gần);
/// - điểm = trọng số x (gần, đúng sở thích nhóm của người dùng, điểm họ đã chấm tại đó). Khi người dùng muốn nơi
///   "chất lượng" ([SearchIntent.quality]) thì điểm họ đã chấm được coi trọng nhất, vì đó là dữ liệu thật duy nhất;
/// - từ khóa chỉ đẩy những nơi có tên chứa từ khóa lên trước, và chỉ khi có ít nhất một nơi như vậy.
List<IntentHit> rankByIntent({
  required Iterable<Place> places,
  required SearchIntent intent,
  required Iterable<NoteSignal> notes,
  LatLng? near,
  double radiusM = kIntentRadiusM,
  int limit = kMaxIntentResults,
}) {
  if (limit <= 0) return const <IntentHit>[];
  final List<NoteSignal> live = <NoteSignal>[for (final NoteSignal n in notes) if (!n.isDeleted) n];
  final Map<NoteCategory, double> prefs = categoryPreferences(live);
  final List<String> keywords = <String>[
    for (final String k in intent.keywords)
      if (foldVietnamese(k).isNotEmpty) foldVietnamese(k),
  ];

  final double wDistance = intent.quality ? 0.30 : 0.55;
  final double wPreference = intent.quality ? 0.20 : 0.30;
  final double wMine = intent.quality ? 0.50 : 0.15;

  final List<_Scored> scored = <_Scored>[];
  for (final Place p in places) {
    if (!intent.categories.contains(p.category)) continue;
    double? d;
    if (near != null) {
      d = haversineM(near, p.position);
      if (d > radiusM) continue;
    }
    final int? rating = ratingNear(p, live);
    final double distanceScore = d == null ? 0.5 : 1 - d / radiusM;
    final double preferenceScore = prefs.isEmpty ? 0.5 : (prefs[p.category] ?? 0.0);
    final double mineScore = rating == null ? 0.0 : (rating - 1) / 4;
    final double score =
        wDistance * distanceScore + wPreference * preferenceScore + wMine * mineScore;
    final String folded = foldVietnamese(p.name);
    scored.add(_Scored(
      IntentHit(place: p, score: score, distanceM: d, myRating: rating),
      keywords.any((String k) => folded.contains(k)),
    ));
  }

  final bool useKeywords = keywords.isNotEmpty && scored.any((_Scored s) => s.keywordMatch);
  scored.sort((_Scored a, _Scored b) {
    if (useKeywords && a.keywordMatch != b.keywordMatch) return a.keywordMatch ? -1 : 1;
    final int byScore = b.hit.score.compareTo(a.hit.score);
    if (byScore != 0) return byScore;
    final double? da = a.hit.distanceM;
    final double? db = b.hit.distanceM;
    if (da != null && db != null && da != db) return da.compareTo(db);
    final int byName = a.hit.place.name.compareTo(b.hit.place.name);
    if (byName != 0) return byName;
    return a.hit.place.id.compareTo(b.hit.place.id);
  });
  final List<IntentHit> out = <IntentHit>[for (final _Scored s in scored) s.hit];
  return out.length > limit ? out.sublist(0, limit) : out;
}
