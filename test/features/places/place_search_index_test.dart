import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/place_search_index.dart';

const LatLng here = LatLng(10.78, 106.70);

Place p(String id, String name, {NoteCategory c = NoteCategory.food, LatLng pos = here}) => Place(
      id: id,
      name: name,
      category: c,
      position: pos,
      fetchedAt: DateTime.utc(2026, 11, 8),
    );

List<String> ids(List<SearchHit> hits) => <String>[for (final SearchHit h in hits) h.place.id];

void main() {
  group('foldVietnamese', () {
    test('bỏ dấu, chữ thường, gộp khoảng trắng và ký hiệu', () {
      expect(foldVietnamese('Nhà thờ  Đức Bà!'), 'nha tho duc ba');
      expect(foldVietnamese('PHỞ Hòa'), 'pho hoa');
      expect(foldVietnamese('Quán 59 - Cà phê'), 'quan 59 ca phe');
    });

    test('đ và Đ thành d', () {
      expect(foldVietnamese('Đồng Đen'), 'dong den');
    });

    test('dấu rời của chuỗi Unicode tách cũng bị bỏ', () {
      expect(foldVietnamese('Cafe\u0301'), 'cafe');
      expect(foldVietnamese('Đu\u031B\u0301c'), 'duc');
    });

    test('chuỗi toàn ký hiệu thì rỗng', () {
      expect(foldVietnamese('  --  !! '), '');
      expect(foldVietnamese(''), '');
    });
  });

  group('tìm theo tên', () {
    final PlaceSearchIndex index = PlaceSearchIndex(<Place>[
      p('1', 'Nhà thờ Đức Bà', c: NoteCategory.other),
      p('2', 'Chợ Bến Thành'),
      p('3', 'Mười'),
      p('4', 'Mười Quán'),
      p('5', 'Quán Mười'),
    ]);

    test('không phân biệt dấu và hoa thường', () {
      for (final String q in <String>['nha tho duc ba', 'NHÀ THỜ ĐỨC BÀ', 'Nhà Thờ Đức Bà']) {
        expect(ids(index.search(q)), <String>['1'], reason: q);
      }
    });

    test('tìm một phần của tên', () {
      expect(ids(index.search('duc ba')), <String>['1']);
      expect(ids(index.search('nha tho')), <String>['1']);
      expect(ids(index.search('ben th')), <String>['2']); // đầu từ
    });

    test('mức khớp: trùng tên, bắt đầu bằng, chứa nguyên cụm từ', () {
      final List<SearchHit> hits = index.search('muoi');

      expect(ids(hits), <String>['3', '4', '5']);
      expect(hits.map((SearchHit h) => h.score), <int>[100, 80, 70]);
    });

    test('khớp giữa từ là mức thấp nhất', () {
      final List<SearchHit> hits = index.search('hanh'); // trong "Thành"

      expect(ids(hits), <String>['2']);
      expect(hits.single.score, 40);
    });

    test('không có kết quả', () {
      expect(index.search('pizza'), isEmpty);
    });

    test('câu tìm trống hoặc toàn ký hiệu thì không có kết quả', () {
      expect(index.search(''), isEmpty);
      expect(index.search('   '), isEmpty);
      expect(index.search('!!!'), isEmpty);
    });

    test('lọc theo nhóm', () {
      expect(ids(index.search('quan', categories: <NoteCategory>{NoteCategory.other})), isEmpty);
      expect(ids(index.search('nha', categories: <NoteCategory>{NoteCategory.other})), <String>['1']);
    });

    test('giới hạn số kết quả', () {
      expect(index.search('muoi', limit: 2), hasLength(2));
      expect(index.search('muoi', limit: 0), isEmpty);
    });

    test('kích thước chỉ mục', () {
      expect(index.size, 5);
    });
  });

  group('xếp hạng khi cùng mức khớp', () {
    test('gần hơn thì lên trước khi có điểm so sánh', () {
      final PlaceSearchIndex index = PlaceSearchIndex(<Place>[
        p('xa', 'Cà phê Mười', pos: const LatLng(10.90, 106.70)),
        p('gan', 'Cà phê Mười', pos: const LatLng(10.781, 106.70)),
      ]);

      final List<SearchHit> hits = index.search('ca phe muoi', near: here);

      expect(ids(hits), <String>['gan', 'xa']);
      expect(hits.first.distanceM, lessThan(hits.last.distanceM!));
    });

    test('mức khớp cao luôn thắng khoảng cách', () {
      final PlaceSearchIndex index = PlaceSearchIndex(<Place>[
        p('gan', 'Quán Mười Hai', pos: const LatLng(10.7801, 106.70)),
        p('xa', 'Mười', pos: const LatLng(10.90, 106.70)),
      ]);

      expect(ids(index.search('muoi', near: here)), <String>['xa', 'gan']);
    });

    test('không có điểm so sánh thì tên ngắn hơn lên trước, rồi theo id', () {
      final PlaceSearchIndex index = PlaceSearchIndex(<Place>[
        p('b', 'Cà phê Sân Vườn Lớn'),
        p('c', 'Cà phê Sân Vườn'),
        p('a', 'Cà phê Sân Vườn'),
      ]);

      final List<SearchHit> hits = index.search('san vuon'); // cả ba cùng mức khớp 70

      expect(hits.map((SearchHit h) => h.score).toSet(), <int>{70});
      expect(ids(hits), <String>['a', 'c', 'b']);
      expect(hits.every((SearchHit h) => h.distanceM == null), isTrue);
    });
  });
}
