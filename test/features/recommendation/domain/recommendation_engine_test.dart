import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/place_candidate.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/recommendation.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/recommendation_reason.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/score_weights.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/time_slot.dart';
import 'package:smart_travel_journal/features/recommendation/domain/recommendation_engine.dart';

final DateTime _t = DateTime.utc(2026, 10, 5);

Note note(
  String id, {
  NoteCategory category = NoteCategory.cafe,
  int? rating,
}) =>
    Note(
      id: id,
      title: 'N$id',
      category: category,
      rating: rating,
      position: const LatLng(10.7769, 106.7009),
      createdAt: _t,
      updatedAt: _t,
    );

PlaceCandidate cand(
  String id, {
  NoteCategory category = NoteCategory.cafe,
  double distanceM = 250,
  int ratingSum = 0,
  int ratingCount = 0,
}) =>
    PlaceCandidate(
      note: note(id, category: category),
      distanceM: distanceM,
      ratingSum: ratingSum,
      ratingCount: ratingCount,
    );

List<Note> cafeFan(int n) => <Note>[
      for (int i = 0; i < n; i++) note('u$i', rating: 5),
    ];

final DateTime morning = DateTime(2026, 10, 5, 8);
final DateTime evening = DateTime(2026, 10, 5, 20);

void main() {
  const RecommendationEngine engine = RecommendationEngine();

  group('TimeSlot.fromHour', () {
    test('biên các khung giờ (Bảng 2.13)', () {
      expect(TimeSlot.fromHour(5), TimeSlot.morning);
      expect(TimeSlot.fromHour(9), TimeSlot.morning);
      expect(TimeSlot.fromHour(10), TimeSlot.noon);
      expect(TimeSlot.fromHour(13), TimeSlot.noon);
      expect(TimeSlot.fromHour(14), TimeSlot.afternoon);
      expect(TimeSlot.fromHour(17), TimeSlot.afternoon);
      expect(TimeSlot.fromHour(18), TimeSlot.evening);
      expect(TimeSlot.fromHour(21), TimeSlot.evening);
      expect(TimeSlot.fromHour(22), TimeSlot.night);
      expect(TimeSlot.fromHour(23), TimeSlot.night);
      expect(TimeSlot.fromHour(0), TimeSlot.night);
      expect(TimeSlot.fromHour(4), TimeSlot.night);
    });
  });

  group('ScoreWeights', () {
    test('mặc định có tổng bằng 1', () {
      expect(const ScoreWeights().sum, closeTo(1, 1e-12));
    });

    test('withoutCategory: wc = 0 và tổng vẫn bằng 1, giữ tỷ lệ ba cái còn lại', () {
      final ScoreWeights w = const ScoreWeights().withoutCategory();
      expect(w.category, 0);
      expect(w.sum, closeTo(1, 1e-12));
      expect(w.distance / w.rating, closeTo(0.35 / 0.20, 1e-12));
      expect(w.distance, closeTo(0.5, 1e-12));
    });
  });

  group('distanceScore (2.2)', () {
    test('ngay tại chỗ = 1, nửa bán kính = 0,5, biên = 0', () {
      expect(engine.distanceScore(0, 1000), 1);
      expect(engine.distanceScore(500, 1000), closeTo(0.5, 1e-12));
      expect(engine.distanceScore(1000, 1000), 0);
    });

    test('vượt bán kính bị chặn ở 0', () {
      expect(engine.distanceScore(2500, 1000), 0);
    });
  });

  group('bayesRating (2.4)', () {
    test('chưa có lượt chấm: bằng trung bình chung', () {
      expect(
        engine.bayesRating(ratingSum: 0, ratingCount: 0, globalAverage: 3.4),
        closeTo(3.4, 1e-12),
      );
    });

    test('một lượt 5 sao bị kéo về trung bình: (3·3 + 5)/(3 + 1) = 3,5', () {
      expect(
        engine.bayesRating(ratingSum: 5, ratingCount: 1, globalAverage: 3),
        closeTo(3.5, 1e-12),
      );
    });

    test('nhiều lượt: tiến sát điểm thật ((9 + 50)/13 ≈ 4,54)', () {
      expect(
        engine.bayesRating(ratingSum: 50, ratingCount: 10, globalAverage: 3),
        closeTo(4.5385, 1e-3),
      );
    });

    test('nơi nhiều lượt cao hơn nơi một lượt 5 sao', () {
      final double few = engine.bayesRating(
          ratingSum: 5, ratingCount: 1, globalAverage: 3);
      final double many = engine.bayesRating(
          ratingSum: 48, ratingCount: 10, globalAverage: 3);
      expect(many, greaterThan(few));
    });
  });

  group('globalAverage', () {
    test('không có đánh giá nào: mức trung tính 3', () {
      expect(engine.globalAverage(<PlaceCandidate>[cand('a')]), 3);
    });

    test('trung bình theo lượt chấm, không theo địa điểm', () {
      final double avg = engine.globalAverage(<PlaceCandidate>[
        cand('a', ratingSum: 10, ratingCount: 2), 
        cand('b', ratingSum: 2, ratingCount: 1),
      ]);
      expect(avg, closeTo(12 / 3, 1e-12));
    });
  });

  group('categoryAffinity (2.3)', () {
    test('chưa có ghi chú: mọi danh mục bằng nhau = 1', () {
      final Map<NoteCategory, double> a = engine.categoryAffinity(<Note>[]);
      expect(a.values.every((double v) => v == 1), isTrue);
    });

    test('"cảnh báo" không nằm trong hồ sơ', () {
      expect(engine.categoryAffinity(<Note>[]).containsKey(NoteCategory.warning),
          isFalse);
      expect(RecommendationEngine.recommendableCategories, hasLength(6));
    });

    test('2 ghi chú cà phê chấm 5: cà phê = 1, danh mục khác = 1/11', () {
      final Map<NoteCategory, double> a = engine.categoryAffinity(cafeFan(2));
      expect(a[NoteCategory.cafe], closeTo(1, 1e-12));
      expect(a[NoteCategory.food], closeTo(1 / 11, 1e-12));
    });

    test('ghi chú chưa chấm tính trọng số 3: danh mục khác = 1/4', () {
      final Map<NoteCategory, double> a =
          engine.categoryAffinity(<Note>[note('u')]);
      expect(a[NoteCategory.cafe], closeTo(1, 1e-12));
      expect(a[NoteCategory.food], closeTo(0.25, 1e-12));
    });

    test('danh mục chưa dùng vẫn khác 0 nhờ làm trơn Laplace', () {
      expect(engine.categoryAffinity(cafeFan(10))[NoteCategory.lodging],
          greaterThan(0));
    });

    test('ghi chú cảnh báo không làm đổi hồ sơ', () {
      final Map<NoteCategory, double> a = engine.categoryAffinity(<Note>[
        note('w', category: NoteCategory.warning, rating: 5),
      ]);
      expect(a.values.every((double v) => v == 1), isTrue);
    });
  });

  group('timeScore (Bảng 2.13)', () {
    test('một vài giá trị trong bảng', () {
      expect(engine.timeScore(NoteCategory.cafe, TimeSlot.morning), 1.0);
      expect(engine.timeScore(NoteCategory.cafe, TimeSlot.evening), 0.6);
      expect(engine.timeScore(NoteCategory.lodging, TimeSlot.night), 1.0);
      expect(engine.timeScore(NoteCategory.food, TimeSlot.noon), 1.0);
      expect(engine.timeScore(NoteCategory.other, TimeSlot.night), 0.5);
    });

    test('mọi danh mục gợi ý được đều có đủ 5 khung giờ trong [0, 1]', () {
      for (final NoteCategory c in RecommendationEngine.recommendableCategories) {
        final List<double>? row = RecommendationEngine.timePrior[c];
        expect(row, isNotNull, reason: '$c thiếu trong bảng');
        expect(row, hasLength(TimeSlot.values.length));
        expect(row!.every((double v) => v >= 0 && v <= 1), isTrue);
      }
    });

    test('danh mục cảnh báo = 0', () {
      expect(engine.timeScore(NoteCategory.warning, TimeSlot.morning), 0);
    });
  });

  group('rank: điểm tổng hợp (2.1)', () {
    test('ví dụ có hồ sơ: .35·.75 + .30·1 + .20·.5 + .15·1 = 0,8125', () {
      final List<Recommendation> r = engine.rank(
        candidates: <PlaceCandidate>[cand('c1', distanceM: 250)],
        userNotes: cafeFan(5),
        radiusM: 1000,
        now: morning,
      );

      final Recommendation x = r.single;
      expect(x.breakdown.distance, closeTo(0.75, 1e-12));
      expect(x.breakdown.category, closeTo(1, 1e-12));
      expect(x.breakdown.rating, closeTo(0.5, 1e-12));
      expect(x.breakdown.time, closeTo(1, 1e-12));
      expect(x.score, closeTo(0.8125, 1e-12));
    });

    test('đổi khung giờ chỉ đổi thành phần giờ: tối thấp hơn sáng 0,15·(1 − 0,6)', () {
      double scoreAt(DateTime t) => engine
          .rank(
            candidates: <PlaceCandidate>[cand('c1', distanceM: 250)],
            userNotes: cafeFan(5),
            radiusM: 1000,
            now: t,
          )
          .single
          .score;

      expect(scoreAt(morning) - scoreAt(evening), closeTo(0.06, 1e-12));
    });

    test('khởi đầu lạnh (< 5 ghi chú): bỏ wc, chia lại trọng số', () {
      final Recommendation x = engine
          .rank(
            candidates: <PlaceCandidate>[cand('c1', distanceM: 250)],
            userNotes: cafeFan(4),
            radiusM: 1000,
            now: morning,
          )
          .single;

      expect(x.breakdown.weights.category, 0);
      expect(x.breakdown.weights.sum, closeTo(1, 1e-12));
      expect(x.score, closeTo(0.5125 / 0.70, 1e-12));
    });

    test('đúng 5 ghi chú thì đã dùng hồ sơ (biên)', () {
      final Recommendation x = engine
          .rank(
            candidates: <PlaceCandidate>[cand('c1')],
            userNotes: cafeFan(5),
            radiusM: 1000,
            now: morning,
          )
          .single;
      expect(x.breakdown.weights.category, 0.30);
    });

    test('điểm luôn nằm trong [0, 1]', () {
      final List<Recommendation> r = engine.rank(
        candidates: <PlaceCandidate>[
          cand('a', distanceM: 0, ratingSum: 50, ratingCount: 10),
          cand('b', distanceM: 5000),
        ],
        userNotes: cafeFan(10),
        radiusM: 1000,
        now: morning,
      );
      for (final Recommendation x in r) {
        expect(x.score, inInclusiveRange(0, 1));
      }
    });

    test('đánh giá cao hơn thì Sr cao hơn, mọi thứ khác bằng nhau', () {
      final List<Recommendation> r = engine.rank(
        candidates: <PlaceCandidate>[
          cand('low', ratingSum: 2, ratingCount: 1),
          cand('high', ratingSum: 5, ratingCount: 1),
        ],
        userNotes: <Note>[],
        radiusM: 1000,
        now: morning,
      );
      expect(r.first.note.id, 'high');
      expect(r.first.breakdown.rating, greaterThan(r.last.breakdown.rating));
    });
  });

  group('rank: thứ tự và loại trừ', () {
    test('nơi gần hơn xếp trước khi mọi thứ khác bằng nhau', () {
      final List<Recommendation> r = engine.rank(
        candidates: <PlaceCandidate>[
          cand('far', distanceM: 800),
          cand('near', distanceM: 100),
        ],
        userNotes: <Note>[],
        radiusM: 1000,
        now: morning,
      );
      expect(r.map((Recommendation x) => x.note.id), <String>['near', 'far']);
    });

    test('hòa điểm và hòa khoảng cách: xếp theo id để thứ tự xác định', () {
      final List<Recommendation> r = engine.rank(
        candidates: <PlaceCandidate>[cand('b'), cand('a')],
        userNotes: <Note>[],
        radiusM: 1000,
        now: morning,
      );
      expect(r.map((Recommendation x) => x.note.id), <String>['a', 'b']);
    });

    test('topK cắt bớt kết quả', () {
      final List<Recommendation> r = engine.rank(
        candidates: <PlaceCandidate>[
          for (int i = 0; i < 5; i++) cand('c$i', distanceM: 100.0 * (i + 1)),
        ],
        userNotes: <Note>[],
        radiusM: 1000,
        now: morning,
        topK: 3,
      );
      expect(r, hasLength(3));
    });

    test('topK <= 0 hoặc không ứng viên: rỗng', () {
      expect(
        engine.rank(
          candidates: <PlaceCandidate>[cand('a')],
          userNotes: <Note>[],
          radiusM: 1000,
          now: morning,
          topK: 0,
        ),
        isEmpty,
      );
      expect(
        engine.rank(
          candidates: const <PlaceCandidate>[],
          userNotes: <Note>[],
          radiusM: 1000,
          now: morning,
        ),
        isEmpty,
      );
    });

    test('bỏ qua địa điểm "cảnh báo"', () {
      final List<Recommendation> r = engine.rank(
        candidates: <PlaceCandidate>[
          cand('w', category: NoteCategory.warning),
          cand('ok'),
        ],
        userNotes: <Note>[],
        radiusM: 1000,
        now: morning,
      );
      expect(r.map((Recommendation x) => x.note.id), <String>['ok']);
    });

    test('khung giờ đổi thứ hạng: sáng ưu tiên cà phê, đêm ưu tiên lưu trú', () {
      List<String> order(DateTime t) => engine
          .rank(
            candidates: <PlaceCandidate>[
              cand('cafe', category: NoteCategory.cafe, distanceM: 300),
              cand('hotel', category: NoteCategory.lodging, distanceM: 300),
            ],
            userNotes: <Note>[],
            radiusM: 1000,
            now: t,
          )
          .map((Recommendation x) => x.note.id)
          .toList();

      expect(order(DateTime(2026, 10, 5, 8)), <String>['cafe', 'hotel']);
      expect(order(DateTime(2026, 10, 5, 23)), <String>['hotel', 'cafe']);
    });
  });

  // test/features/recommendation/domain/recommendation_engine_test.dart
  group('rank: lý do gợi ý', () {
    List<RecommendationReason> reasonsOf({
      required DateTime now,
      List<Note>? userNotes,
      PlaceCandidate? candidate,
    }) =>
        engine
            .rank(
              candidates: <PlaceCandidate>[candidate ?? cand('c1', distanceM: 300)],
              userNotes: userNotes ?? cafeFan(5),
              radiusM: 1000,
              now: now,
            )
            .single
            .reasons;

    test('có hồ sơ, đúng giờ: khoảng cách, danh mục ưa thích, hợp khung giờ', () {
      expect(
        reasonsOf(now: morning),
        <RecommendationReason>[
          const NearbyReason(300),
          const FavoriteCategoryReason(NoteCategory.cafe),
          const GoodTimeReason(TimeSlot.morning),
        ],
      );
    });

    test('lệch giờ: không có lý do khung giờ', () {
      expect(
        reasonsOf(now: evening),
        <RecommendationReason>[
          const NearbyReason(300),
          const FavoriteCategoryReason(NoteCategory.cafe),
        ],
      );
    });

    test('khởi đầu lạnh: không nêu danh mục ưa thích dù Sc cao', () {
      expect(
        reasonsOf(now: morning, userNotes: cafeFan(2)),
        <RecommendationReason>[
          const NearbyReason(300),
          const GoodTimeReason(TimeSlot.morning),
        ],
      );
    });

    test('danh mục không phải sở thích: không có lý do danh mục', () {
      final List<RecommendationReason> r = reasonsOf(
        now: morning,
        candidate: cand('f', category: NoteCategory.food, distanceM: 300),
      );
      expect(r.whereType<FavoriteCategoryReason>(), isEmpty);
    });

    test('đánh giá cao (r_b ≥ 4): thêm lý do kèm điểm Bayes', () {
      final List<RecommendationReason> r = reasonsOf(
        now: evening,
        candidate: cand('c1', distanceM: 300, ratingSum: 50, ratingCount: 10),
      );
      final HighlyRatedReason hr = r.whereType<HighlyRatedReason>().single;
      // Trung bình chung chỉ có chính ứng viên này (5,0): (3·5 + 50)/13
      expect(hr.rating, closeTo(65 / 13, 1e-9));
    });

    test('một lượt 4 sao giữa vùng có nơi 2 sao không đủ gọi là "đánh giá cao"',
        () {
      // C = (4 + 2)/2 = 3, nên r_b của "x" = (3·3 + 4)/(3 + 1) = 3,25 < 4.
      final List<Recommendation> r = engine.rank(
        candidates: <PlaceCandidate>[
          cand('x', distanceM: 300, ratingSum: 4, ratingCount: 1),
          cand('y', distanceM: 300, ratingSum: 2, ratingCount: 1),
        ],
        userNotes: cafeFan(5),
        radiusM: 1000,
        now: evening,
      );
      final Recommendation x =
          r.firstWhere((Recommendation e) => e.note.id == 'x');
      expect(x.reasons.whereType<HighlyRatedReason>(), isEmpty);
    });

    test('nơi một lượt 4 sao là ứng viên duy nhất: C = 4 nên r_b = 4,0 đạt ngưỡng',
        () {
      // Ghi lại hành vi có chủ ý: "cao" là so với vùng lân cận, không phải tuyệt đối.
      final HighlyRatedReason hr = reasonsOf(
        now: evening,
        candidate: cand('c1', distanceM: 300, ratingSum: 4, ratingCount: 1),
      ).whereType<HighlyRatedReason>().single;
      expect(hr.rating, closeTo(4.0, 1e-12));
    });

    test('lý do khoảng cách luôn đứng đầu', () {
      expect(reasonsOf(now: morning).first, isA<NearbyReason>());
    });
  });
}