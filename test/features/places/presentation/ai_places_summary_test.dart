import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/presentation/ai_places_summary.dart';

AiSuggestion s(String id, NoteCategory cat, double score, {double dist = 100}) =>
    AiSuggestion(
      place: Place(
        id: id,
        name: id,
        category: cat,
        position: const LatLng(10.77, 106.70),
        fetchedAt: DateTime.utc(2026, 10, 22),
      ),
      distanceM: dist,
      score: score,
      reason: 'r',
      generatedAt: DateTime.utc(2026, 10, 22),
    );

void main() {
  test('nhóm theo danh mục: nhóm có điểm cao nhất đứng trước, trong nhóm sắp theo điểm', () {
    final List<CategoryGroup> g = groupByCategory(<AiSuggestion>[
      s('c1', NoteCategory.cafe, 0.5),
      s('f1', NoteCategory.food, 0.9),
      s('c2', NoteCategory.cafe, 0.7),
    ]);

    expect(g.map((CategoryGroup x) => x.category), <NoteCategory>[
      NoteCategory.food,
      NoteCategory.cafe,
    ]);
    expect(g[1].items.map((AiSuggestion x) => x.place.id), <String>['c2', 'c1']);
  });

  test('hòa điểm: nơi gần hơn đứng trước', () {
    final List<CategoryGroup> g = groupByCategory(<AiSuggestion>[
      s('xa', NoteCategory.cafe, 0.5, dist: 900),
      s('gan', NoteCategory.cafe, 0.5, dist: 100),
    ]);
    expect(g.single.items.map((AiSuggestion x) => x.place.id), <String>['gan', 'xa']);
  });

  test('tóm tắt đếm theo từng danh mục', () {
    expect(
      suggestionSummary(<AiSuggestion>[
        s('f1', NoteCategory.food, 0.9),
        s('f2', NoteCategory.food, 0.8),
        s('c1', NoteCategory.cafe, 0.5),
      ]),
      '3 gợi ý: 2 ăn uống, 1 cà phê',
    );
  });

  test('danh sách rỗng: tóm tắt rỗng', () {
    expect(suggestionSummary(const <AiSuggestion>[]), '');
  });
}