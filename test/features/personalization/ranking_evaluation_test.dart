import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/personalization/domain/ranking_evaluation.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';

import '../../helpers/personalization_test_data.dart';

final List<Place> places = <Place>[
  testPlace('c1', 'Cà phê Quen', 120, c: NoteCategory.cafe),
  testPlace('c2', 'Cà phê Gần', 80, c: NoteCategory.cafe),
  testPlace('f1', 'Quán Cơm', 60),
];

List<VisitSample> visitsAtC1(int n) => <VisitSample>[
      for (int i = 0; i < n; i++)
        VisitSample(
          placeId: 'c1',
          category: NoteCategory.cafe,
          position: here,
          at: DateTime.utc(2026, 11, 1 + i, 5),
        ),
    ];

void main() {
  test('cùng nhóm, leave-one-out: lịch sử đẩy nơi hay ghé lên hạng 1, hai cách kia xếp hạng 2', () {
    final RankingEvaluation e = evaluateRankings(visits: visitsAtC1(3), places: places);

    expect(e.n, 3);
    expect(e.skipped, 0);
    expect(e.methods[RankingMethod.distanceOnly]!.mrr, closeTo(0.5, 1e-9));
    // trong cùng nhóm, sở thích nhóm không phân biệt được ứng viên nên (ii) trùng (i)
    expect(e.methods[RankingMethod.withCategory]!.mrr, closeTo(0.5, 1e-9));
    expect(e.methods[RankingMethod.withHistory]!.mrr, closeTo(1.0, 1e-9));
    expect(e.methods[RankingMethod.withHistory]!.hit3Rate, 1.0);
  });

  test('chỉ dùng lượt ghé trước đó: lượt đầu chưa có hồ sơ nên vẫn hạng 2', () {
    final RankingEvaluation e = evaluateRankings(
      visits: visitsAtC1(3),
      places: places,
      mode: HistoryMode.pastOnly,
    );

    expect(e.methods[RankingMethod.withHistory]!.mrr, closeTo((0.5 + 1 + 1) / 3, 1e-9));
    expect(e.methods[RankingMethod.distanceOnly]!.mrr, closeTo(0.5, 1e-9));
  });

  test('mọi nhóm: sở thích nhóm rồi lịch sử cải thiện dần (1/3, 1/2, 1)', () {
    final RankingEvaluation e = evaluateRankings(
      visits: visitsAtC1(3),
      places: places,
      scope: EvalScope.allCategories,
    );

    expect(e.methods[RankingMethod.distanceOnly]!.mrr, closeTo(1 / 3, 1e-9));
    expect(e.methods[RankingMethod.withCategory]!.mrr, closeTo(0.5, 1e-9));
    expect(e.methods[RankingMethod.withHistory]!.mrr, closeTo(1.0, 1e-9));
    expect(e.methods[RankingMethod.distanceOnly]!.hit3Rate, 1.0);
  });

  test('nơi đã ghé không nằm trong tập ứng viên thì bị bỏ, không tính vào n', () {
    final RankingEvaluation e = evaluateRankings(
      visits: <VisitSample>[
        VisitSample(placeId: 'ma', category: NoteCategory.cafe, position: here, at: DateTime.utc(2026, 11, 1)),
        VisitSample(placeId: 'c1', category: NoteCategory.cafe, position: away(9000), at: DateTime.utc(2026, 11, 2)),
      ],
      places: places,
    );

    expect(e.n, 0);
    expect(e.skipped, 2);
    expect(e.methods[RankingMethod.withHistory]!.mrr, 0.0);
  });

  test('không có lượt ghé nào: báo cáo rỗng, không lỗi', () {
    final RankingEvaluation e = evaluateRankings(visits: const <VisitSample>[], places: places);

    expect(e.n, 0);
    expect(e.format(), contains('n = 0'));
  });

  test('hit@k đếm đúng hạng', () {
    final MethodScore s = MethodScore()..add(1)..add(4)..add(7);

    expect(s.hit3Rate, closeTo(1 / 3, 1e-9));
    expect(s.hit5Rate, closeTo(2 / 3, 1e-9));
    expect(s.mrr, closeTo((1 + 0.25 + 1 / 7) / 3, 1e-9));
  });

  test('báo cáo in đủ ba cách và xuất JSON', () {
    final RankingEvaluation e = evaluateRankings(visits: visitsAtC1(2), places: places);

    final String text = e.format();
    expect(text, contains('hit@3'));
    expect(text, contains('(iii) + lịch sử'));
    expect((e.toJson()['methods']! as Map<String, Object?>).keys, <String>['distanceOnly', 'withCategory', 'withHistory']);
  });
}
