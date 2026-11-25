import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/domain/entities/search_intent.dart';

Map<String, Object?> json({
  Object? categories = const <String>['ca_phe'],
  Object? keywords = const <String>[],
  Object? quality = false,
  Object? summary = 'Bạn tìm quán cà phê',
}) =>
    <String, Object?>{
      'categories': categories,
      'keywords': keywords,
      'quality': quality,
      'summary': summary,
    };

void main() {
  group('SearchIntent.tryFromJson', () {
    test('đọc đủ các trường', () {
      final SearchIntent? i = SearchIntent.tryFromJson(
        json(categories: <String>['an_uong', 'ca_phe'], keywords: <String>['pizza'], quality: true),
      );

      expect(i?.categories, <NoteCategory>{NoteCategory.food, NoteCategory.cafe});
      expect(i?.keywords, <String>['pizza']);
      expect(i?.quality, isTrue);
      expect(i?.summary, 'Bạn tìm quán cà phê');
    });

    test('bỏ nhóm lạ; không còn nhóm nào hợp lệ thì null', () {
      expect(SearchIntent.tryFromJson(json(categories: <Object?>['hack', 5, null, 'ca_phe']))?.categories,
          <NoteCategory>{NoteCategory.cafe});
      expect(SearchIntent.tryFromJson(json(categories: <String>['hack'])), isNull);
      expect(SearchIntent.tryFromJson(json(categories: <String>[])), isNull);
      expect(SearchIntent.tryFromJson(json(categories: 'ca_phe')), isNull);
    });

    test('từ khóa được gọt: cắt khoảng trắng, bỏ rỗng, trùng, quá dài, sai kiểu; tối đa 5', () {
      final SearchIntent? i = SearchIntent.tryFromJson(json(
        keywords: <Object?>['  pizza ', 'pizza', '', 'x' * 31, 7, null, 'lẩu', 'a', 'b', 'c', 'd'],
      ));

      expect(i?.keywords, <String>['pizza', 'lẩu', 'a', 'b', 'c']);
    });

    test('quality chỉ đúng khi là true thật sự', () {
      expect(SearchIntent.tryFromJson(json(quality: true))?.quality, isTrue);
      for (final Object? v in <Object?>['true', 1, null, 'yes']) {
        expect(SearchIntent.tryFromJson(json(quality: v))?.quality, isFalse, reason: '$v');
      }
    });

    test('tóm tắt được cắt khoảng trắng và giới hạn 140 ký tự; thiếu thì rỗng', () {
      expect(SearchIntent.tryFromJson(json(summary: '  Ngắn  '))?.summary, 'Ngắn');
      expect(SearchIntent.tryFromJson(json(summary: 'x' * 400))?.summary.length, 140);
      expect(SearchIntent.tryFromJson(json(summary: null))?.summary, '');
    });

    test('không phải đối tượng thì null', () {
      for (final Object? bad in <Object?>[null, 'x', 5, <Object?>[]]) {
        expect(SearchIntent.tryFromJson(bad), isNull, reason: '$bad');
      }
    });
  });

  test('toJson: nhóm được sắp theo tên để ổn định, và đọc lại ra đúng ý định', () {
    const SearchIntent i = SearchIntent(
      categories: <NoteCategory>{NoteCategory.food, NoteCategory.cafe},
      keywords: <String>['pizza'],
      quality: true,
      summary: 'Bạn tìm pizza',
    );

    final Map<String, Object?> j = i.toJson();

    expect(j['categories'], <String>['an_uong', 'ca_phe']);
    expect(SearchIntent.tryFromJson(j), i);
  });
}
