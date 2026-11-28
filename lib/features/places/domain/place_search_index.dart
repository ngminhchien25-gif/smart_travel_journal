import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/geo_utils.dart';
import '../../notes/domain/entities/note_category.dart';
import '../../personalization/domain/preference_model.dart';
import 'entities/place.dart';

Map<int, String> _buildFoldMap() {
  const Map<String, String> groups = <String, String>{
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  final Map<int, String> map = <int, String>{};
  groups.forEach((String base, String chars) {
    for (final int rune in chars.runes) {
      map[rune] = base;
    }
  });
  return map;
}

final Map<int, String> _foldMap = _buildFoldMap();

/// Chữ thường, bỏ dấu tiếng Việt (cả dạng dựng sẵn lẫn dấu rời), chỉ giữ chữ và số, gộp khoảng trắng.
/// "Nhà thờ  Đức Bà!" thành "nha tho duc ba".
String foldVietnamese(String input) {
  final StringBuffer out = StringBuffer();
  for (final int rune in input.toLowerCase().runes) {
    if (rune >= 0x0300 && rune <= 0x036F) continue; // dấu rời của chuỗi Unicode tách
    final String? base = _foldMap[rune];
    if (base != null) {
      out.write(base);
      continue;
    }
    final bool alnum = (rune >= 0x30 && rune <= 0x39) || (rune >= 0x61 && rune <= 0x7A);
    out.write(alnum ? String.fromCharCode(rune) : ' ');
  }
  return out.toString().split(' ').where((String t) => t.isNotEmpty).join(' ');
}

class SearchHit extends Equatable {
  const SearchHit({required this.place, required this.score, this.distanceM});

  final Place place;

  /// Càng cao càng khớp: 100 trùng tên, 80 bắt đầu bằng câu tìm, 70 chứa nguyên cụm từ, 60 mọi từ đều khớp
  /// đầu từ, 40 chứa chuỗi ở giữa từ.
  final int score;

  /// Khoảng cách tới điểm [near] khi tìm; null nếu không cho điểm.
  final double? distanceM;

  @override
  List<Object?> get props => <Object?>[place, score, distanceM];
}

class _Entry {
  _Entry(this.place, this.folded) : tokens = folded.split(' ');

  final Place place;
  final String folded;
  final List<String> tokens;
}

/// Tìm địa điểm theo tên, không cần mạng, không phân biệt dấu và hoa thường.
class PlaceSearchIndex {
  PlaceSearchIndex(Iterable<Place> places)
      : _entries = <_Entry>[
          for (final Place p in places) _Entry(p, foldVietnamese(p.name)),
        ];

  final List<_Entry> _entries;

  int get size => _entries.length;

  Iterable<Place> get places => _entries.map((_Entry e) => e.place);

  int _score(String q, List<String> qTokens, _Entry e) {
    if (e.folded.isEmpty) return 0;
    if (e.folded == q) return 100;
    if (e.folded.startsWith(q)) return 80;
    if (' ${e.folded} '.contains(' $q ')) return 70;
    final bool allTokens = qTokens.every(
      (String t) => e.tokens.any((String w) => w.startsWith(t)),
    );
    if (allTokens) return 60;
    if (e.folded.contains(q)) return 40;
    return 0;
  }

  static int _compare(SearchHit a, SearchHit b, [PreferenceModel? preferences]) {
    if (a.score != b.score) return b.score.compareTo(a.score);
    final double? da = a.distanceM;
    final double? db = b.distanceM;
    if (da != null && db != null && da != db) return da.compareTo(db);
    // Cùng mức khớp, cùng khoảng cách: nơi người dùng gần gũi hơn (từ lịch sử) lên trước.
    if (preferences != null) {
      final int byAffinity =
          preferences.placeAffinity(b.place.id).compareTo(preferences.placeAffinity(a.place.id));
      if (byAffinity != 0) return byAffinity;
    }
    final int byLength = a.place.name.length.compareTo(b.place.name.length);
    if (byLength != 0) return byLength;
    return a.place.id.compareTo(b.place.id);
  }

  List<SearchHit> search(
    String query, {
    LatLng? near,
    Set<NoteCategory>? categories,
    int limit = 20,
    PreferenceModel? preferences,
  }) {
    final String q = foldVietnamese(query);
    if (q.isEmpty || limit <= 0) return const <SearchHit>[];
    final List<String> qTokens = q.split(' ');
    final List<SearchHit> hits = <SearchHit>[];
    for (final _Entry e in _entries) {
      if (categories != null && !categories.contains(e.place.category)) continue;
      final int score = _score(q, qTokens, e);
      if (score <= 0) continue;
      hits.add(SearchHit(
        place: e.place,
        score: score,
        distanceM: near == null ? null : haversineM(near, e.place.position),
      ));
    }
    hits.sort((SearchHit a, SearchHit b) => _compare(a, b, preferences));
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }
}
