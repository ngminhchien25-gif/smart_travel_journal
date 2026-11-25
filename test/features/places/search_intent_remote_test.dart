import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/core/utils/either_x.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/data/search_intent_remote.dart';

import '../../helpers/place_event_test_data.dart';

void main() {
  test('gửi đúng câu tìm tới /ai/search-intent và đọc ý định', () async {
    final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{
          'categories': <String>['ca_phe'],
          'keywords': <String>['trà sữa'],
          'quality': true,
          'summary': 'Bạn tìm quán trà sữa',
        }));

    final r = await SearchIntentRemote(api.dio).fetch('quán trà sữa ngon');

    final intent = r.rightOrNull!;
    expect(intent.categories, <NoteCategory>{NoteCategory.cafe});
    expect(intent.keywords, <String>['trà sữa']);
    expect(intent.quality, isTrue);
    expect(api.requests.single.path, '/ai/search-intent');
    expect(api.requests.single.method, 'POST');
    expect(api.requests.single.data, <String, Object?>{'query': 'quán trà sữa ngon'}); // chỉ có câu tìm
  });

  test('chờ AI lâu hơn thời gian mặc định', () async {
    final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{
          'categories': <String>['khac'], 'keywords': <String>[], 'quality': false, 'summary': '',
        }));

    await SearchIntentRemote(api.dio).fetch('nhà thờ');

    expect(api.requests.single.receiveTimeout, const Duration(seconds: 45));
  });

  test('phản hồi không hợp lệ (không có nhóm nào, sai dạng): báo lỗi', () async {
    for (final Object? body in <Object?>[
      <String, Object?>{'categories': <String>[], 'keywords': <String>[]},
      <Object?>[1, 2],
      'chuoi',
    ]) {
      final FakeApi api = FakeApi((_) => jsonBody(body));

      final r = await SearchIntentRemote(api.dio).fetch('nhà thờ');

      expect(r.leftOrNull, isA<ServerFailure>(), reason: '$body');
    }
  });

  test('lỗi của máy chủ: dùng câu tiếng Việt mà máy chủ trả về', () async {
    final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{'detail': 'Dịch vụ AI trả lỗi'}, status: 502));

    final r = await SearchIntentRemote(api.dio).fetch('nhà thờ');

    expect(r.leftOrNull?.message, 'Dịch vụ AI trả lỗi');
  });

  test('bị giới hạn tần suất (429) và chưa đăng nhập (401)', () async {
    final FakeApi limited = FakeApi((_) => jsonBody(<String, Object?>{}, status: 429));
    final FakeApi anon = FakeApi((_) => jsonBody(<String, Object?>{}, status: 401));

    expect((await SearchIntentRemote(limited.dio).fetch('nhà thờ')).leftOrNull?.message, contains('thử lại sau'));
    expect((await SearchIntentRemote(anon.dio).fetch('nhà thờ')).leftOrNull?.message, contains('đăng nhập'));
  });

  test('mất mạng: lỗi mạng, không ném ngoại lệ', () async {
    final FakeApi api = FakeApi((RequestOptions o) => throw connectionError(o));

    final r = await SearchIntentRemote(api.dio).fetch('nhà thờ');

    expect(r.leftOrNull, isA<NetworkFailure>());
  });
}
