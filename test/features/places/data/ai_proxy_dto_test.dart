import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/data/ai_config.dart';
import 'package:smart_travel_journal/features/places/data/repositories/ai_recommender_impl.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/recommendation/domain/entities/time_slot.dart';

AiContext context({Map<NoteCategory, double>? profile}) => AiContext(
      slot: TimeSlot.morning,
      hour: 8,
      topK: 5,
      profile: profile,
      places: <PlaceDistance>[
        PlaceDistance(
          place: Place(
            id: 'node/1',
            name: 'Cà phê A',
            category: NoteCategory.cafe,
            position: const LatLng(10.7769, 106.7009),
            fetchedAt: DateTime.utc(2026, 10, 11),
          ),
          distanceM: 249.6,
        ),
      ],
    );

void main() {
  group('buildAiRequestBody', () {
    test('chỉ chứa các trường đã định: không có tọa độ và không có nội dung ghi chú', () {
      final Map<String, dynamic> body = buildAiRequestBody(context());

      expect(body.keys.toSet(), <String>{'hour', 'time_slot', 'profile', 'places', 'top_k'});
      final Map<String, dynamic> place = (body['places'] as List<dynamic>).single as Map<String, dynamic>;
      expect(place.keys.toSet(), <String>{'id', 'name', 'category', 'distance_m'});
    });

    test('giá trị được chuẩn hóa: khung giờ theo tên, khoảng cách làm tròn, danh mục theo id', () {
      final Map<String, dynamic> body = buildAiRequestBody(context());
      final Map<String, dynamic> place = (body['places'] as List<dynamic>).single as Map<String, dynamic>;

      expect(body['time_slot'], 'morning');
      expect(body['hour'], 8);
      expect(body['top_k'], 5);
      expect(place['distance_m'], 250);
      expect(place['category'], 'ca_phe');
    });

    test('không có hồ sơ: profile = null', () {
      expect(buildAiRequestBody(context())['profile'], isNull);
    });

    test('có hồ sơ: khóa là id danh mục, giá trị làm tròn 3 chữ số', () {
      final Map<String, dynamic> body = buildAiRequestBody(
        context(profile: <NoteCategory, double>{
          NoteCategory.cafe: 1,
          NoteCategory.food: 0.0909090909,
        }),
      );
      expect(body['profile'], <String, double>{'ca_phe': 1.0, 'an_uong': 0.091});
    });
  });

  group('parseAiResponse', () {
    test('đọc các mục hợp lệ', () {
      final List<AiPick> r = parseAiResponse(<String, dynamic>{
        'items': <Object>[
          <String, dynamic>{'place_id': 'node/1', 'score': 0.8, 'reason': 'Gần'},
          <String, dynamic>{'place_id': 'node/2', 'score': 1, 'reason': 'Hợp giờ'},
        ],
      });
      expect(r.map((AiPick p) => p.placeId), <String>['node/1', 'node/2']);
      expect(r.last.score, 1.0);
    });

    test('bỏ qua mục sai kiểu', () {
      final List<AiPick> r = parseAiResponse(<String, dynamic>{
        'items': <Object>[
          <String, dynamic>{'place_id': 'a', 'score': '0.5', 'reason': 'x'},
          <String, dynamic>{'place_id': 1, 'score': 0.5, 'reason': 'x'},
          <String, dynamic>{'place_id': 'b', 'score': 0.5},
          'rác',
          <String, dynamic>{'place_id': 'ok', 'score': 0.5, 'reason': 'x'},
        ],
      });
      expect(r.map((AiPick p) => p.placeId), <String>['ok']);
    });

    test('sai cấu trúc: ném FormatException', () {
      expect(() => parseAiResponse('x'), throwsFormatException);
      expect(() => parseAiResponse(<String, dynamic>{}), throwsFormatException);
      expect(() => parseAiResponse(<String, dynamic>{'items': 3}), throwsFormatException);
    });
  });

  group('AiConfig', () {
    test('thiếu địa chỉ hoặc khóa: chưa cấu hình', () {
      expect(const AiConfig(baseUrl: '', appKey: 'k').isConfigured, isFalse);
      expect(const AiConfig(baseUrl: 'http://x', appKey: '').isConfigured, isFalse);
      expect(const AiConfig(baseUrl: 'http://x', appKey: 'k').isConfigured, isTrue);
    });

    test('bỏ dấu gạch chéo thừa ở cuối địa chỉ', () {
      expect(
        const AiConfig(baseUrl: 'http://127.0.0.1:8000//', appKey: 'k').normalizedBaseUrl,
        'http://127.0.0.1:8000',
      );
    });
  });

  test('chưa cấu hình: trả ValidationFailure ngay, không gọi mạng', () async {
    final AiRecommenderImpl impl = AiRecommenderImpl(
      Dio(),
      const AiConfig(baseUrl: '', appKey: ''),
    );

    final r = await impl.recommend(context());

    expect(r.fold((Failure f) => f, (_) => null), isA<ValidationFailure>());
  });
}