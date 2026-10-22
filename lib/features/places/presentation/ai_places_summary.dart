import '../../notes/domain/entities/note_category.dart';
import '../domain/entities/ai_suggestion.dart';

class CategoryGroup {
  const CategoryGroup(this.category, this.items);

  final NoteCategory category;
  final List<AiSuggestion> items;
}

int _byScore(AiSuggestion a, AiSuggestion b) {
  final int c = b.score.compareTo(a.score);
  return c != 0 ? c : a.distanceM.compareTo(b.distanceM);
}

List<CategoryGroup> groupByCategory(List<AiSuggestion> items) {
  final Map<NoteCategory, List<AiSuggestion>> by = <NoteCategory, List<AiSuggestion>>{};
  for (final AiSuggestion s in items) {
    by.putIfAbsent(s.place.category, () => <AiSuggestion>[]).add(s);
  }
  final List<CategoryGroup> groups = <CategoryGroup>[
    for (final MapEntry<NoteCategory, List<AiSuggestion>> e in by.entries)
      CategoryGroup(e.key, e.value..sort(_byScore)),
  ];
  groups.sort((CategoryGroup a, CategoryGroup b) {
    final int c = _byScore(a.items.first, b.items.first);
    return c != 0 ? c : a.category.index.compareTo(b.category.index);
  });
  return groups;
}

String suggestionSummary(List<AiSuggestion> items) {
  if (items.isEmpty) return '';
  final String parts = groupByCategory(items)
      .map((CategoryGroup g) => '${g.items.length} ${g.category.label.toLowerCase()}')
      .join(', ');
  return '${items.length} gợi ý: $parts';
}