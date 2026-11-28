import 'package:equatable/equatable.dart';

import '../../../notes/domain/entities/note_category.dart';
import 'place.dart';

const int _maxKeywords = 5;
const int _maxKeywordLength = 30;
const int _maxSummaryLength = 140;

/// Ý định tìm kiếm do AI hiểu từ câu tìm ("quán ăn ngon", "địa điểm hẹn hò"): nhóm địa điểm, từ khóa có thể nằm
/// trong tên, có muốn nơi chất lượng không. AI chỉ hiểu câu tìm; việc chọn địa điểm làm trên máy.
class SearchIntent extends Equatable {
  const SearchIntent({
    required this.categories,
    this.keywords = const <String>[],
    this.quality = false,
    this.summary = '',
  });

  final Set<NoteCategory> categories;
  final List<String> keywords;
  final bool quality;
  final String summary;

  Map<String, Object?> toJson() => <String, Object?>{
        'categories': <String>[for (final NoteCategory c in categories) c.id]..sort(),
        'keywords': keywords,
        'quality': quality,
        'summary': summary,
      };

  /// Null nếu không có nhóm hợp lệ nào hoặc dữ liệu sai dạng. Từ khóa, tóm tắt được gọt cho gọn.
  static SearchIntent? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final Object? rawCategories = json['categories'];
    if (rawCategories is! List) return null;
    final Set<NoteCategory> categories = <NoteCategory>{};
    for (final Object? id in rawCategories) {
      for (final NoteCategory c in NoteCategory.values) {
        if (c.id == id) categories.add(c);
      }
    }
    if (categories.isEmpty) return null;

    final List<String> keywords = <String>[];
    final Object? rawKeywords = json['keywords'];
    if (rawKeywords is List) {
      for (final Object? k in rawKeywords) {
        if (k is! String || keywords.length >= _maxKeywords) continue;
        final String t = k.trim();
        if (t.isNotEmpty && t.length <= _maxKeywordLength && !keywords.contains(t)) keywords.add(t);
      }
    }

    final Object? rawSummary = json['summary'];
    String summary = rawSummary is String ? rawSummary.trim() : '';
    if (summary.length > _maxSummaryLength) summary = summary.substring(0, _maxSummaryLength);

    return SearchIntent(
      categories: categories,
      keywords: keywords,
      quality: json['quality'] == true,
      summary: summary,
    );
  }

  @override
  List<Object?> get props => <Object?>[categories, keywords, quality, summary];
}

/// Một địa điểm trong kết quả tìm theo ý định.
class IntentHit extends Equatable {
  const IntentHit({
    required this.place,
    required this.score,
    this.distanceM,
    this.myRating,
    this.reasons = const <String>[],
  });

  final Place place;

  /// 0..1: kết hợp khoảng cách, sở thích của người dùng và điểm họ đã chấm.
  final double score;
  final double? distanceM;

  /// Điểm (1 đến 5) người dùng đã chấm cho một ghi chú ngay tại địa điểm này, nếu có.
  final int? myRating;

  /// Lý do ngắn ("Bạn đã ghé nhiều lần"...). Chỉ có khi do dữ liệu cá nhân hóa thật của người dùng.
  final List<String> reasons;

  @override
  List<Object?> get props => <Object?>[place, score, distanceM, myRating, reasons];
}
