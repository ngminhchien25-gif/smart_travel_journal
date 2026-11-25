import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/domain/entities/note_signal.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/entities/search_intent.dart';
import 'package:smart_travel_journal/features/places/domain/intent_ranking.dart';

const LatLng here = LatLng(10.78, 106.70);

LatLng away(double meters) => LatLng(here.latitude + meters / 111320.0, here.longitude);

Place place(String id, String name, double meters, {NoteCategory c = NoteCategory.food}) => Place(
      id: id,
      name: name,
      category: c,
      position: away(meters),
      fetchedAt: DateTime.utc(2026, 11, 8),
    );

NoteSignal note(double meters, {NoteCategory c = NoteCategory.food, int? rating, bool deleted = false}) =>
    NoteSignal(category: c, position: away(meters), rating: rating, isDeleted: deleted);

const SearchIntent food = SearchIntent(categories: <NoteCategory>{NoteCategory.food});

List<String> ids(List<IntentHit> hits) => <String>[for (final IntentHit h in hits) h.place.id];

List<IntentHit> rank(
  List<Place> places, {
  SearchIntent intent = food,
  List<NoteSignal> notes = const <NoteSignal>[],
  LatLng? near = here,
  double radiusM = kIntentRadiusM,
  int limit = kMaxIntentResults,
}) =>
    rankByIntent(places: places, intent: intent, notes: notes, near: near, radiusM: radiusM, limit: limit);

void main() {
  group('categoryPreferences', () {
    test('không có ghi chú: rỗng', () {
      expect(categoryPreferences(const <NoteSignal>[]), isEmpty);
    });

    test('so với nhóm được ghi chú nhiều nhất, mỗi ghi chú tính theo điểm đã chấm', () {
      final Map<NoteCategory, double> p = categoryPreferences(<NoteSignal>[
        note(0, c: NoteCategory.cafe, rating: 5),
        note(0, c: NoteCategory.cafe, rating: 5),
        note(0, c: NoteCategory.food, rating: 1),
      ]);

      expect(p[NoteCategory.cafe], 1.0);
      expect(p[NoteCategory.food], closeTo(0.1, 1e-9));
    });

    test('ghi chú chưa chấm điểm tính là 3; ghi chú đã xóa bị bỏ qua', () {
      final Map<NoteCategory, double> p = categoryPreferences(<NoteSignal>[
        note(0, c: NoteCategory.cafe),
        note(0, c: NoteCategory.food, rating: 5, deleted: true),
      ]);

      expect(p, <NoteCategory, double>{NoteCategory.cafe: 1.0});
    });
  });

  group('ratingNear', () {
    final Place cafe = place('c', 'Cà phê', 0, c: NoteCategory.cafe);

    test('lấy điểm cao nhất của các ghi chú ngay tại địa điểm', () {
      expect(ratingNear(cafe, <NoteSignal>[note(10, rating: 3), note(30, rating: 5)]), 5);
    });

    test('bỏ qua ghi chú ở xa, đã xóa hoặc chưa chấm điểm', () {
      expect(
        ratingNear(cafe, <NoteSignal>[note(500, rating: 5), note(5, rating: 5, deleted: true), note(5)]),
        isNull,
      );
    });
  });

  group('rankByIntent', () {
    test('chỉ lấy đúng nhóm và trong bán kính; gần thì lên trước', () {
      final List<IntentHit> hits = rank(<Place>[
        place('xa-nhom-sai', 'Cà phê', 50, c: NoteCategory.cafe),
        place('b', 'B', 1000),
        place('a', 'A', 100),
        place('ngoai', 'C', 4000),
      ]);

      expect(ids(hits), <String>['a', 'b']);
      expect(hits.first.distanceM, closeTo(100, 1));
      expect(hits.first.score, greaterThan(hits.last.score));
    });

    test('bán kính tùy chọn', () {
      expect(ids(rank(<Place>[place('a', 'A', 100), place('b', 'B', 1000)], radiusM: 500)), <String>['a']);
    });

    test('không biết vị trí: không lọc xa gần, khoảng cách không ảnh hưởng, xếp theo tên', () {
      final List<IntentHit> hits = rank(
        <Place>[place('c', 'Cơm', 9000), place('a', 'An', 10), place('b', 'Bún', 50000)],
        near: null,
      );

      expect(ids(hits), <String>['a', 'b', 'c']);
      expect(hits.every((IntentHit h) => h.distanceM == null), isTrue);
    });

    test('từ khóa: nơi có tên chứa từ khóa lên trước dù xa hơn', () {
      final List<IntentHit> hits = rank(
        <Place>[place('gan', 'Quán Cơm', 100), place('xa', 'Pizza House', 2500)],
        intent: const SearchIntent(categories: <NoteCategory>{NoteCategory.food}, keywords: <String>['pizza']),
      );

      expect(ids(hits), <String>['xa', 'gan']);
    });

    test('từ khóa không phân biệt dấu và hoa thường', () {
      final List<IntentHit> hits = rank(
        <Place>[place('gan', 'Quán Cơm', 100), place('xa', 'Quán LẨU Bò', 2500)],
        intent: const SearchIntent(categories: <NoteCategory>{NoteCategory.food}, keywords: <String>['lau']),
      );

      expect(ids(hits), <String>['xa', 'gan']);
    });

    test('không nơi nào khớp từ khóa: bỏ qua từ khóa, xếp theo khoảng cách', () {
      final List<IntentHit> hits = rank(
        <Place>[place('xa', 'Cơm', 2500), place('gan', 'Bún', 100)],
        intent: const SearchIntent(categories: <NoteCategory>{NoteCategory.food}, keywords: <String>['sushi']),
      );

      expect(ids(hits), <String>['gan', 'xa']);
    });

    test('sở thích theo nhóm của người dùng được ưu tiên', () {
      final List<IntentHit> hits = rank(
        <Place>[place('food', 'Cơm', 100), place('cafe', 'Cà phê', 300, c: NoteCategory.cafe)],
        intent: const SearchIntent(categories: <NoteCategory>{NoteCategory.food, NoteCategory.cafe}),
        notes: <NoteSignal>[
          note(5000, c: NoteCategory.cafe, rating: 5),
          note(5000, c: NoteCategory.cafe, rating: 5),
          note(5000, c: NoteCategory.food, rating: 1),
        ],
      );

      expect(ids(hits), <String>['cafe', 'food']); // xa hơn nhưng đúng sở thích
    });

    group('nơi người dùng đã chấm điểm', () {
      final List<Place> two = <Place>[place('x', 'Chưa ghi chú', 100), place('y', 'Đã chấm 5 sao', 1500)];
      final List<NoteSignal> notes = <NoteSignal>[note(1500, rating: 5)];

      test('muốn nơi chất lượng: điểm đã chấm thắng khoảng cách', () {
        final List<IntentHit> hits = rank(
          two,
          notes: notes,
          intent: const SearchIntent(categories: <NoteCategory>{NoteCategory.food}, quality: true),
        );

        expect(ids(hits), <String>['y', 'x']);
        expect(hits.first.myRating, 5);
        expect(hits.last.myRating, isNull);
      });

      test('không đòi chất lượng: điểm đã chấm chỉ có trọng số nhỏ, gần vẫn thắng', () {
        expect(ids(rank(two, notes: notes)), <String>['x', 'y']);
      });

      test('ghi chú đã xóa hoặc ở xa không tính là đã chấm', () {
        final List<IntentHit> hits = rank(
          two,
          notes: <NoteSignal>[note(1500, rating: 5, deleted: true), note(1000, rating: 5)],
          intent: const SearchIntent(categories: <NoteCategory>{NoteCategory.food}, quality: true),
        );

        expect(hits.every((IntentHit h) => h.myRating == null), isTrue);
      });
    });

    test('giới hạn số kết quả', () {
      final List<Place> many = <Place>[for (int i = 0; i < 10; i++) place('p$i', 'P$i', 10.0 * (i + 1))];

      expect(rank(many, limit: 3), hasLength(3));
      expect(rank(many, limit: 0), isEmpty);
      expect(ids(rank(many, limit: 3)), <String>['p0', 'p1', 'p2']);
    });

    test('không có địa điểm nào thuộc nhóm: rỗng', () {
      expect(rank(<Place>[place('c', 'Cà phê', 10, c: NoteCategory.cafe)]), isEmpty);
    });

    test('điểm nằm trong 0..1', () {
      final List<IntentHit> hits = rank(
        <Place>[place('a', 'A', 0), place('b', 'B', 2999)],
        notes: <NoteSignal>[note(0, rating: 5)],
        intent: const SearchIntent(categories: <NoteCategory>{NoteCategory.food}, quality: true),
      );

      for (final IntentHit h in hits) {
        expect(h.score, inInclusiveRange(0, 1));
      }
    });
  });
}
