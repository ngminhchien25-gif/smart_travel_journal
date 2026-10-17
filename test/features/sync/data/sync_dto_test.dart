import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/sync/data/sync_dto.dart';
import 'package:smart_travel_journal/features/sync/domain/entities/sync_models.dart';

final DateTime t1 = DateTime.utc(2026, 10, 14, 1, 2, 3, 456);
final DateTime t2 = DateTime.utc(2026, 10, 14, 2, 0);

Note note({
  String? content = 'Ngon',
  bool deleted = false,
  String? journeyId,
}) =>
    Note(
      id: 'a',
      title: 'Cà phê muối',
      content: content,
      category: NoteCategory.cafe,
      rating: 4,
      isPublic: true,
      position: const LatLng(10.7769, 106.7009),
      journeyId: journeyId,
      imagePaths: const <String>['/anh.jpg'],
      createdAt: t1,
      updatedAt: t2,
      isDeleted: deleted,
    );

Map<String, dynamic> serverJson({Object? deletedAt, Map<String, dynamic>? over}) =>
    <String, dynamic>{
      'id': 'a',
      'category_id': 'ca_phe',
      'journey_id': null,
      'title': 'Cà phê muối',
      'content': 'Ngon',
      'rating': 4,
      'is_public': true,
      'lat': 10.7769,
      'lng': 106.7009,
      'created_at': '2026-10-14T01:02:03.456+00:00',
      'updated_at': '2026-10-14T02:00:00+00:00',
      'deleted_at': deletedAt,
      'server_updated_at': '2026-10-14T02:00:01+00:00',
      ...?over,
    };

void main() {
  group('noteToSyncJson', () {
    test('các trường và định dạng', () {
      final Map<String, dynamic> j = noteToSyncJson(note(journeyId: 'j1'));

      expect(j['id'], 'a');
      expect(j['category_id'], 'ca_phe');
      expect(j['journey_id'], 'j1');
      expect(j['title'], 'Cà phê muối');
      expect(j['content'], 'Ngon');
      expect(j['rating'], 4);
      expect(j['is_public'], true);
      expect(j['lat'], 10.7769);
      expect(j['lng'], 106.7009);
      expect(j['created_at'], '2026-10-14T01:02:03.456Z');
      expect(j['updated_at'], '2026-10-14T02:00:00.000Z');
      expect(j['deleted_at'], isNull);
    });

    test('thời gian luôn là UTC có hậu tố Z, kể cả khi đầu vào là giờ địa phương', () {
      final Note local = note().copyWith(updatedAt: DateTime(2026, 10, 14, 9));
      expect((noteToSyncJson(local)['updated_at'] as String).endsWith('Z'), isTrue);
    });

    test('không gửi đường dẫn ảnh (máy chủ chưa hỗ trợ ảnh)', () {
      expect(noteToSyncJson(note()).values.any((Object? v) => v == '/anh.jpg'), isFalse);
      expect(noteToSyncJson(note()).containsKey('image_paths'), isFalse);
    });

    test('ghi chú đã xóa: deleted_at = updatedAt và không gửi nội dung', () {
      final Map<String, dynamic> j = noteToSyncJson(note(deleted: true));
      expect(j['deleted_at'], '2026-10-14T02:00:00.000Z');
      expect(j['content'], isNull);
    });

    test('nội dung quá 5000 ký tự bị cắt, đúng 5000 giữ nguyên', () {
      expect((noteToSyncJson(note(content: 'a' * 5000))['content'] as String).length, 5000);
      expect((noteToSyncJson(note(content: 'a' * 5001))['content'] as String).length, 5000);
    });

    test('cắt theo ký tự, không tách đôi ký tự emoji', () {
      final String s = (noteToSyncJson(note(content: '😀' * 5001))['content'] as String);
      expect(s.runes.length, 5000);
    });

    test('nội dung null giữ null', () {
      expect(noteToSyncJson(note(content: null))['content'], isNull);
    });
  });

  group('noteFromServerJson', () {
    test('đọc đủ trường, đánh dấu đã đồng bộ, không có ảnh', () {
      final Note n = noteFromServerJson(serverJson());

      expect(n.id, 'a');
      expect(n.category, NoteCategory.cafe);
      expect(n.title, 'Cà phê muối');
      expect(n.content, 'Ngon');
      expect(n.rating, 4);
      expect(n.isPublic, isTrue);
      expect(n.position, const LatLng(10.7769, 106.7009));
      expect(n.createdAt, t1);
      expect(n.updatedAt, t2);
      expect(n.isSynced, isTrue);
      expect(n.isDeleted, isFalse);
      expect(n.imagePaths, isEmpty);
    });

    test('thời gian đọc ra luôn là UTC', () {
      expect(noteFromServerJson(serverJson()).updatedAt.isUtc, isTrue);
      final Note n = noteFromServerJson(
        serverJson(over: <String, dynamic>{'updated_at': '2026-10-14T09:00:00+07:00'}),
      );
      expect(n.updatedAt.isUtc, isTrue);
      expect(n.updatedAt, t2);
    });

    test('có deleted_at: isDeleted', () {
      expect(noteFromServerJson(serverJson(deletedAt: '2026-10-14T02:00:00+00:00')).isDeleted, isTrue);
    });

    test('danh mục lạ từ máy chủ mới hơn rơi về "khác"', () {
      final Note n = noteFromServerJson(
        serverJson(over: <String, dynamic>{'category_id': 'moi_tu_server'}),
      );
      expect(n.category, NoteCategory.other);
    });

    test('lat/lng là số nguyên vẫn đọc được', () {
      final Note n = noteFromServerJson(
        serverJson(over: <String, dynamic>{'lat': 10, 'lng': 106}),
      );
      expect(n.position, const LatLng(10, 106));
    });

    test('thiếu trường hoặc sai kiểu: FormatException', () {
      expect(() => noteFromServerJson('x'), throwsFormatException);
      expect(() => noteFromServerJson(<String, dynamic>{}), throwsFormatException);
      expect(() => noteFromServerJson(serverJson(over: <String, dynamic>{'title': null})), throwsFormatException);
      expect(() => noteFromServerJson(serverJson(over: <String, dynamic>{'lat': 'x'})), throwsFormatException);
      expect(() => noteFromServerJson(serverJson(over: <String, dynamic>{'updated_at': 'không phải ngày'})), throwsFormatException);
    });
  });

  group('parsePushResults', () {
    test('đủ ba trạng thái, bản của máy chủ đi kèm với stale', () {
      final List<PushResultItem> r = parsePushResults(<String, dynamic>{
        'results': <Object>[
          <String, dynamic>{'id': 'a', 'status': 'applied', 'server_note': null},
          <String, dynamic>{'id': 'b', 'status': 'stale', 'server_note': serverJson()},
          <String, dynamic>{'id': 'c', 'status': 'rejected', 'server_note': null},
        ],
      });

      expect(r.map((PushResultItem i) => i.status),
          <PushStatus>[PushStatus.applied, PushStatus.stale, PushStatus.rejected]);
      expect(r[1].serverNote?.title, 'Cà phê muối');
      expect(r[0].serverNote, isNull);
    });

    test('trạng thái lạ hoặc mục hỏng bị bỏ qua (lượt sau thử lại)', () {
      final List<PushResultItem> r = parsePushResults(<String, dynamic>{
        'results': <Object>[
          <String, dynamic>{'id': 'a', 'status': 'tuong-lai'},
          <String, dynamic>{'status': 'applied'},
          'rác',
          <String, dynamic>{'id': 'ok', 'status': 'applied'},
        ],
      });
      expect(r.map((PushResultItem i) => i.noteId), <String>['ok']);
    });

    test('thiếu results: FormatException', () {
      expect(() => parsePushResults(<String, dynamic>{}), throwsFormatException);
      expect(() => parsePushResults('x'), throwsFormatException);
    });
  });

  group('parsePullPage', () {
    test('đọc danh sách, con trỏ và has_more', () {
      final PullPage p = parsePullPage(<String, dynamic>{
        'items': <Object>[serverJson()],
        'next_cursor': 'abc',
        'has_more': true,
      });
      expect(p.items, hasLength(1));
      expect(p.nextCursor, 'abc');
      expect(p.hasMore, isTrue);
    });

    test('next_cursor null được chấp nhận', () {
      final PullPage p = parsePullPage(<String, dynamic>{
        'items': <Object>[],
        'next_cursor': null,
        'has_more': false,
      });
      expect(p.nextCursor, isNull);
    });

    test('sai cấu trúc: FormatException', () {
      expect(() => parsePullPage(<String, dynamic>{'items': 1, 'has_more': true}), throwsFormatException);
      expect(() => parsePullPage(<String, dynamic>{'items': <Object>[]}), throwsFormatException);
      expect(() => parsePullPage(null), throwsFormatException);
    });
  });
}