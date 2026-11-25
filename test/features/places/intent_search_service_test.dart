import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/core/utils/either_x.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/data/intent_search_service.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/entities/search_intent.dart';
import 'package:smart_travel_journal/features/places/domain/repositories/search_intent_source.dart';

const LatLng here = LatLng(10.78, 106.70);

Place place(String id, String name, double meters, NoteCategory c) => Place(
      id: id,
      name: name,
      category: c,
      position: LatLng(here.latitude + meters / 111320.0, here.longitude),
      fetchedAt: DateTime.utc(2026, 11, 8),
    );

class FakeSource implements SearchIntentSource {
  FakeSource(this.result);

  Either<Failure, SearchIntent> result;
  final List<String> queries = <String>[];

  @override
  Future<Either<Failure, SearchIntent>> fetch(String query) async {
    queries.add(query);
    return result;
  }
}

void main() {
  const SearchIntent cafes = SearchIntent(categories: <NoteCategory>{NoteCategory.cafe}, summary: 'Cà phê');
  final List<Place> all = <Place>[
    place('c2', 'Cà phê Xa', 1200, NoteCategory.cafe),
    place('c1', 'Cà phê Gần', 100, NoteCategory.cafe),
    place('f1', 'Cơm', 50, NoteCategory.food),
  ];

  test('hỏi AI rồi chọn và xếp hạng địa điểm trên máy', () async {
    final FakeSource source = FakeSource(const Right<Failure, SearchIntent>(cafes));
    final IntentSearchService s = IntentSearchService(source: source, places: () => all);

    final r = await s.run('quán cà phê', near: here);

    final IntentSearchResult res = r.rightOrNull!;
    expect(res.intent, cafes);
    expect(res.hits.map((IntentHit h) => h.place.id), <String>['c1', 'c2']);
  });

  test('câu tìm được gọn khoảng trắng trước khi gửi', () async {
    final FakeSource source = FakeSource(const Right<Failure, SearchIntent>(cafes));

    await IntentSearchService(source: source, places: () => all).run('  quán   cà  phê ', near: here);

    expect(source.queries, <String>['quán cà phê']);
  });

  test('câu tìm quá ngắn: báo lỗi và không hỏi AI', () async {
    final FakeSource source = FakeSource(const Right<Failure, SearchIntent>(cafes));

    final r = await IntentSearchService(source: source, places: () => all).run(' a ');

    expect(r.leftOrNull, isA<ValidationFailure>());
    expect(source.queries, isEmpty);
  });

  test('AI lỗi: trả lỗi, không đụng tới danh sách địa điểm', () async {
    final FakeSource source = FakeSource(const Left<Failure, SearchIntent>(NetworkFailure('mất mạng')));
    bool touched = false;
    final IntentSearchService s = IntentSearchService(
      source: source,
      places: () {
        touched = true;
        return all;
      },
    );

    final r = await s.run('quán cà phê', near: here);

    expect(r.leftOrNull?.message, 'mất mạng');
    expect(touched, isFalse);
  });

  test('không biết vị trí vẫn tìm được', () async {
    final FakeSource source = FakeSource(const Right<Failure, SearchIntent>(cafes));

    final r = await IntentSearchService(source: source, places: () => all).run('quán cà phê');

    expect(r.rightOrNull?.hits, hasLength(2));
  });
}
