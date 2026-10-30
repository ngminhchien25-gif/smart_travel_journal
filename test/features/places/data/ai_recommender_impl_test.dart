import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/data/ai_config.dart';
import 'package:smart_travel_journal/features/places/data/repositories/ai_recommender_impl.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/time_slot.dart';

import '../../../helpers/fake_http_adapter.dart';

final AiContext ctx = AiContext(
  slot: TimeSlot.morning,
  hour: 8,
  topK: 5,
  places: <PlaceDistance>[
    PlaceDistance(
      place: Place(
        id: 'node/1',
        name: 'Cà phê A',
        category: NoteCategory.cafe,
        position: const LatLng(10.7769, 106.7009),
        fetchedAt: DateTime.utc(2026, 10, 11),
      ),
      distanceM: 250,
    ),
  ],
);

const AiConfig config = AiConfig(
  baseUrl: 'http://127.0.0.1:8000',
  appKey: 'khoa',
);

Failure left(Either<Failure, List<AiPick>> r) =>
    r.fold<Failure>((Failure f) => f, (_) => fail('Mong đợi Left'));

Future<Either<Failure, List<AiPick>>> callWith(
  FakeHttpAdapter adapter, {
  AiConfig cfg = config,
}) => AiRecommenderImpl(dioWith(adapter), cfg).recommend(ctx);

void main() {
  test('thành công: đọc lựa chọn, gửi đúng địa chỉ và khóa ứng dụng', () async {
    final FakeHttpAdapter adapter = FakeHttpAdapter(
      (_) => jsonBody(<String, dynamic>{
        'items': <Object>[
          <String, dynamic>{
            'place_id': 'node/1',
            'score': 0.9,
            'reason': 'Gần bạn',
          },
        ],
      }),
    );

    final Either<Failure, List<AiPick>> r = await callWith(adapter);

    expect(r.getOrElse((_) => <AiPick>[]).single.placeId, 'node/1');
    expect(
      adapter.lastRequest!.uri.toString(),
      'http://127.0.0.1:8000/ai/recommend',
    );
    expect(adapter.lastRequest!.method, 'POST');
    expect(adapter.lastRequest!.headers['X-App-Key'], 'khoa');
  });
  test('đọc best_for và tip nếu có, bỏ nếu rỗng hoặc sai kiểu', () async {
    final FakeHttpAdapter adapter = FakeHttpAdapter(
      (_) => jsonBody(<String, dynamic>{
        'items': <Object>[
          <String, dynamic>{
            'place_id': 'node/1',
            'score': 0.9,
            'reason': 'a',
            'best_for': '  nhóm bạn ',
            'tip': 'đi sớm',
          },
          <String, dynamic>{
            'place_id': 'node/2',
            'score': 0.8,
            'reason': 'b',
            'best_for': '',
            'tip': 5,
          },
        ],
      }),
    );

    final List<AiPick> picks = (await callWith(adapter))
        .getOrElse((_) => <AiPick>[]);

    expect(picks[0].bestFor, 'nhóm bạn');
    expect(picks[0].tip, 'đi sớm');
    expect(picks[1].bestFor, isNull);
    expect(picks[1].tip, isNull);
  });
  test('bỏ dấu gạch chéo thừa ở cuối địa chỉ', () async {
    final FakeHttpAdapter adapter = FakeHttpAdapter(
      (_) => jsonBody(<String, dynamic>{'items': <Object>[]}),
    );

    await callWith(
      adapter,
      cfg: const AiConfig(baseUrl: 'http://x:8000//', appKey: 'k'),
    );

    expect(adapter.lastRequest!.uri.toString(), 'http://x:8000/ai/recommend');
  });

  group('phân biệt các loại lỗi', () {
    FakeHttpAdapter failing(DioExceptionType type) => FakeHttpAdapter(
      (RequestOptions o) => throw DioException(requestOptions: o, type: type),
    );

    test('hết thời gian chờ phản hồi: nói rõ là AI trả lời quá lâu', () async {
      final Failure f = left(
        await callWith(failing(DioExceptionType.receiveTimeout)),
      );
      expect(f, isA<NetworkFailure>());
      expect(f.message, contains('phản hồi quá lâu'));
    });

    test('không kết nối được: thông báo khác với hết thời gian chờ', () async {
      for (final DioExceptionType t in <DioExceptionType>[
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
      ]) {
        final Failure f = left(await callWith(failing(t)));
        expect(f, isA<NetworkFailure>(), reason: '$t');
        expect(
          f.message,
          contains('Không kết nối được máy chủ AI'),
          reason: '$t',
        );
        expect(f.message, isNot(contains('phản hồi quá lâu')), reason: '$t');
      }
    });

    test('401: khóa ứng dụng không hợp lệ', () async {
      final Failure f = left(
        await callWith(
          FakeHttpAdapter((_) => jsonBody(<String, dynamic>{}, status: 401)),
        ),
      );
      expect(f, isA<ServerFailure>());
      expect(f.message, 'Cần đăng nhập để dùng AI');
    });

    test('502/503/504: dịch vụ AI tạm thời không khả dụng', () async {
      for (final int code in <int>[502, 503, 504]) {
        final Failure f = left(
          await callWith(
            FakeHttpAdapter((_) => jsonBody(<String, dynamic>{}, status: code)),
          ),
        );
        expect(
          f.message,
          'Dịch vụ AI tạm thời không khả dụng',
          reason: '$code',
        );
      }
    });

    test('mã lỗi khác: nêu mã trong thông báo', () async {
      final Failure f = left(
        await callWith(
          FakeHttpAdapter((_) => jsonBody(<String, dynamic>{}, status: 418)),
        ),
      );
      expect(f.message, contains('418'));
    });

    test('200 nhưng sai cấu trúc: phản hồi AI không hợp lệ', () async {
      final Failure f = left(
        await callWith(
          FakeHttpAdapter((_) => jsonBody(<String, dynamic>{'khac': 1})),
        ),
      );
      expect(f, isA<ServerFailure>());
      expect(f.message, 'Phản hồi AI không hợp lệ');
    });
  });

  test('chưa cấu hình: trả ValidationFailure và không gọi mạng', () async {
    final FakeHttpAdapter adapter = FakeHttpAdapter(
      (_) => jsonBody(<String, dynamic>{'items': <Object>[]}),
    );

    final Failure f = left(
      await callWith(
        adapter,
        cfg: const AiConfig(baseUrl: '', appKey: ''),
      ),
    );

    expect(f, isA<ValidationFailure>());
    expect(adapter.calls, 0);
  });
}
