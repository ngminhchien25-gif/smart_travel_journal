// test/features/insights/ai_trip_narrator_test.dart
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/core/utils/either_x.dart';
import 'package:smart_travel_journal/features/insights/data/ai_trip_narrator_impl.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_narrative.dart';
import 'package:smart_travel_journal/features/places/data/ai_config.dart';

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.respond);

  final ResponseBody Function() respond;
  RequestOptions? last;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    calls++;
    return respond();
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(String body, int status) => ResponseBody.fromString(
  body,
  status,
  headers: <String, List<String>>{
    Headers.contentTypeHeader: <String>[Headers.jsonContentType],
  },
);

const DiaryRequest request = DiaryRequest(
  date: '2026-10-28',
  segments: <DiarySegmentData>[
    DiarySegmentData(
      kind: 'leg',
      start: '08:05',
      minutes: 5,
      mode: 'walk',
      distanceM: 414,
    ),
  ],
);

void main() {
  AiTripNarratorImpl build(
    FakeAdapter a, {
    String baseUrl = 'http://x',
    String key = 'k',
  }) => AiTripNarratorImpl(
    Dio()..httpClientAdapter = a,
    AiConfig(baseUrl: baseUrl, appKey: key),
  );

  test(
    'thành công: gửi đúng địa chỉ, khóa và nội dung; đọc tiêu đề, nội dung',
    () async {
      final FakeAdapter a = FakeAdapter(
        () => jsonBody('{"title":" Tiêu đề ","summary":"Nội dung."}', 200),
      );

      final Either<Failure, TripNarrative> r = await build(a).narrate(request);

      expect(
        r.rightOrNull,
        const TripNarrative(
          title: 'Tiêu đề',
          summary: 'Nội dung.',
          source: NarrativeSource.ai,
        ),
      );
      expect(a.last!.path, 'http://x/ai/diary');
      expect(a.last!.headers['X-App-Key'], 'k');
      expect((a.last!.data as Map<String, Object?>)['date'], '2026-10-28');
    },
  );

  test('máy chủ trả 502: báo dịch vụ tạm thời không khả dụng', () async {
    final Either<Failure, TripNarrative> r = await build(
      FakeAdapter(() => jsonBody('{}', 502)),
    ).narrate(request);

    expect(r.leftOrNull?.message, 'Dịch vụ AI tạm thời không khả dụng');
  });

  test('thiếu nội dung tóm tắt: báo phản hồi không hợp lệ', () async {
    final Either<Failure, TripNarrative> r = await build(
      FakeAdapter(() => jsonBody('{"title":"chỉ có tiêu đề"}', 200)),
    ).narrate(request);

    expect(r.leftOrNull?.message, 'Phản hồi AI không hợp lệ');
  });

  test('chưa cấu hình: báo lỗi và không gọi mạng', () async {
    final FakeAdapter a = FakeAdapter(() => jsonBody('{}', 200));

    final Either<Failure, TripNarrative> r = await build(
      a,
      baseUrl: '',
      key: '',
    ).narrate(request);

    expect(r.leftOrNull, isA<ValidationFailure>());
    expect(a.calls, 0);
  });
  test('không có khóa ứng dụng: vẫn gọi được và không gửi X-App-Key (dùng token đăng nhập)', () async {
    final FakeAdapter a = FakeAdapter(
      () => jsonBody('{"title":"T","summary":"S"}', 200),
    );

    final Either<Failure, TripNarrative> r = await build(
      a,
      key: '',
    ).narrate(request);

    expect(r.isRight(), isTrue);
    expect(a.calls, 1);
    expect(a.last!.headers.containsKey('X-App-Key'), isFalse);
  });
}
