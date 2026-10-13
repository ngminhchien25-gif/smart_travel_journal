import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/data/datasources/overpass_data_source.dart';

void main() {
  group('categoryFromTags', () {
    test('ánh xạ đúng từng nhóm', () {
      expect(categoryFromTags(<String, dynamic>{'amenity': 'cafe'}), NoteCategory.cafe);
      for (final String a in <String>['restaurant', 'fast_food', 'bar', 'pub', 'food_court', 'ice_cream']) {
        expect(categoryFromTags(<String, dynamic>{'amenity': a}), NoteCategory.food, reason: a);
      }
      for (final String t in <String>['hotel', 'hostel', 'guest_house', 'apartment']) {
        expect(categoryFromTags(<String, dynamic>{'tourism': t}), NoteCategory.lodging, reason: t);
      }
      for (final String t in <String>['attraction', 'museum', 'gallery', 'viewpoint', 'zoo', 'theme_park']) {
        expect(categoryFromTags(<String, dynamic>{'tourism': t}), NoteCategory.sightseeing, reason: t);
      }
      for (final String s in <String>['mall', 'supermarket', 'convenience', 'department_store', 'clothes', 'books']) {
        expect(categoryFromTags(<String, dynamic>{'shop': s}), NoteCategory.shopping, reason: s);
      }
    });

    test('loại không hỗ trợ hoặc không có thẻ: null', () {
      expect(categoryFromTags(<String, dynamic>{'amenity': 'bank'}), isNull);
      expect(categoryFromTags(<String, dynamic>{'tourism': 'information'}), isNull);
      expect(categoryFromTags(<String, dynamic>{}), isNull);
    });

    test('cà phê được ưu tiên hơn các thẻ khác', () {
      expect(
        categoryFromTags(<String, dynamic>{'amenity': 'cafe', 'shop': 'mall'}),
        NoteCategory.cafe,
      );
    });
  });

  group('parseOverpass', () {
    final Map<String, dynamic> sample = <String, dynamic>{
      'elements': <Object>[
        <String, dynamic>{
          'type': 'node', 'id': 1, 'lat': 10.77, 'lon': 106.70,
          'tags': <String, dynamic>{'amenity': 'cafe', 'name': 'Cà phê A'},
        },
        <String, dynamic>{
          'type': 'way', 'id': 2,
          'center': <String, dynamic>{'lat': 10.78, 'lon': 106.71},
          'tags': <String, dynamic>{
            'shop': 'mall', 'name': 'Mall B', 'name:vi': 'Trung tâm Thương mại B',
          },
        },
        <String, dynamic>{ 
          'type': 'node', 'id': 3, 'lat': 1.0, 'lon': 1.0,
          'tags': <String, dynamic>{'amenity': 'cafe'},
        },
        <String, dynamic>{ 
          'type': 'node', 'id': 4, 'lat': 1.0, 'lon': 1.0,
          'tags': <String, dynamic>{'amenity': 'bank', 'name': 'Ngân hàng'},
        },
        <String, dynamic>{
          'type': 'node', 'id': 1, 'lat': 10.77, 'lon': 106.70,
          'tags': <String, dynamic>{'amenity': 'cafe', 'name': 'Trùng'},
        },
        <String, dynamic>{ 
          'type': 'node', 'id': 5,
          'tags': <String, dynamic>{'amenity': 'cafe', 'name': 'Không tọa độ'},
        },
        'rác',
      ],
    };

    test('chỉ giữ phần tử hợp lệ, không trùng', () {
      final out = parseOverpass(sample, 123);
      expect(out.map((m) => m.id), <String>['node/1', 'way/2']);
    });

    test('node dùng lat/lon, way dùng center', () {
      final out = parseOverpass(sample, 123);
      expect(out[0].latitude, 10.77);
      expect(out[1].latitude, 10.78);
      expect(out[1].longitude, 106.71);
    });

    test('ưu tiên tên tiếng Việt, ghi nhận danh mục và thời điểm tải', () {
      final out = parseOverpass(sample, 123);
      expect(out[0].name, 'Cà phê A');
      expect(out[1].name, 'Trung tâm Thương mại B');
      expect(out[1].categoryId, NoteCategory.shopping.id);
      expect(out.every((m) => m.fetchedAtMs == 123), isTrue);
    });

    test('tên quá dài bị cắt còn 120 ký tự', () {
      final out = parseOverpass(<String, dynamic>{
        'elements': <Object>[
          <String, dynamic>{
            'type': 'node', 'id': 1, 'lat': 1.0, 'lon': 1.0,
            'tags': <String, dynamic>{'amenity': 'cafe', 'name': 'a' * 300},
          },
        ],
      }, 0);
      expect(out.single.name.length, 120);
    });

    test('danh sách rỗng hợp lệ', () {
      expect(parseOverpass(<String, dynamic>{'elements': <Object>[]}, 0), isEmpty);
    });

    test('sai cấu trúc: ném FormatException', () {
      expect(() => parseOverpass('x', 0), throwsFormatException);
      expect(() => parseOverpass(<String, dynamic>{}, 0), throwsFormatException);
      expect(() => parseOverpass(<String, dynamic>{'elements': 5}, 0), throwsFormatException);
    });
  });

  group('buildOverpassQuery', () {
    final String q = buildOverpassQuery(center: const LatLng(10.777, 106.701), radiusM: 599.6);

    test('có bán kính làm tròn và tọa độ 5 chữ số', () {
      expect(q, contains('around:600,10.77700,106.70100'));
    });

    test('yêu cầu JSON, lấy tâm của đường/quan hệ và giới hạn số phần tử', () {
      expect(q, contains('[out:json]'));
      expect(q, contains('out center $overpassMaxElements;'));
    });

    test('mỗi nhóm đều bắt buộc có tên', () {
      expect('["name"]'.allMatches(q).length, 3);
    });
  });
}