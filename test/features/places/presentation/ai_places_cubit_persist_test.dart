import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/usecases/get_ai_suggestions.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/ai_places_cubit.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/ai_places_state.dart';

const LatLng origin = LatLng(10.853, 106.640);
// Cách `origin` khoảng 1,1 km.
const LatLng farAway = LatLng(10.863, 106.640);

AiSuggestion suggestion(String id) => AiSuggestion(
      place: Place(
        id: id,
        name: 'P$id',
        category: NoteCategory.cafe,
        position: origin,
        fetchedAt: DateTime.utc(2026, 10, 22),
      ),
      distanceM: 250,
      score: 0.8,
      reason: 'Gần bạn',
      generatedAt: DateTime.utc(2026, 10, 22, 8),
    );

class FakeGet extends Fake implements GetAiSuggestions {
  /// Kết quả trả về khi cacheOnly, theo bán kính. Không có khóa = chưa có cache.
  final Map<double, List<AiSuggestion>> cacheByRadius = <double, List<AiSuggestion>>{};

  /// Kết quả trả về khi gọi thật.
  List<AiSuggestion> fresh = <AiSuggestion>[];
  bool failFresh = false;
  final List<GetAiSuggestionsParams> calls = <GetAiSuggestionsParams>[];

  int get realCalls => calls.where((GetAiSuggestionsParams p) => !p.cacheOnly).length;

  @override
  Future<Either<Failure, List<AiSuggestion>>> call(GetAiSuggestionsParams p) async {
    calls.add(p);
    if (p.cacheOnly) {
      final List<AiSuggestion>? items = cacheByRadius[p.radiusM];
      return items == null
          ? const Left<Failure, List<AiSuggestion>>(CacheFailure('Chưa có gợi ý đã lưu'))
          : Right<Failure, List<AiSuggestion>>(items);
    }
    return failFresh
        ? const Left<Failure, List<AiSuggestion>>(ServerFailure('lỗi'))
        : Right<Failure, List<AiSuggestion>>(fresh);
  }
}

void main() {
  late FakeGet get;
  late DateTime now;

  setUp(() {
    get = FakeGet();
    now = DateTime.utc(2026, 10, 22, 8);
  });

  AiPlacesCubit build({bool autoExpand = false}) => AiPlacesCubit(
        getAiSuggestions: get,
        origin: origin,
        autoExpand: autoExpand,
        clock: () => now,
      );

  test('mở lại sau khi khởi động app: khôi phục kết quả đã lưu, không gọi mạng', () async {
    get.cacheByRadius[1000] = <AiSuggestion>[suggestion('a')];
    final AiPlacesCubit c = build();

    await c.attach(origin);

    expect(c.state.status, AiPlacesStatus.success);
    expect(c.state.items.single.place.id, 'a');
    expect(get.realCalls, 0);
    await c.close();
  });

  test('chưa có kết quả đã lưu: giữ trạng thái chờ, không báo lỗi', () async {
    final AiPlacesCubit c = build();

    await c.attach(origin);

    expect(c.state.status, AiPlacesStatus.idle);
    expect(c.state.errorMessage, isNull);
    await c.close();
  });

  test('tự mở rộng: kết quả đã lưu ở bán kính lớn hơn cũng được khôi phục', () async {
    get.cacheByRadius[2000] = <AiSuggestion>[suggestion('a')];
    final AiPlacesCubit c = build(autoExpand: true);

    await c.attach(origin);

    expect(c.state.status, AiPlacesStatus.success);
    expect(c.state.radiusM, 2000);
    expect(c.state.expandedFromM, 1000);
    await c.close();
  });

  test('không tự mở rộng: chỉ tìm kết quả đã lưu ở đúng bán kính đang chọn', () async {
    get.cacheByRadius[2000] = <AiSuggestion>[suggestion('a')];
    final AiPlacesCubit c = build();

    await c.attach(origin);

    expect(c.state.status, AiPlacesStatus.idle);
    await c.close();
  });

  test('đóng rồi mở lại khi kết quả còn mới và chưa đi xa: giữ nguyên, không gọi lại', () async {
    get.fresh = <AiSuggestion>[suggestion('a')];
    final AiPlacesCubit c = build();
    await c.generate();
    final int before = get.calls.length;

    await c.attach(origin);

    expect(c.state.status, AiPlacesStatus.success);
    expect(c.state.items.single.place.id, 'a');
    expect(get.calls.length, before);
    await c.close();
  });

  test('đi xa hơn 300 m: bỏ kết quả cũ, về trạng thái chờ', () async {
    get.fresh = <AiSuggestion>[suggestion('a')];
    final AiPlacesCubit c = build();
    await c.generate();

    await c.attach(farAway);

    expect(c.state.status, AiPlacesStatus.idle);
    expect(c.state.items, isEmpty);
    await c.close();
  });

  test('quá 6 giờ: bỏ kết quả cũ', () async {
    get.fresh = <AiSuggestion>[suggestion('a')];
    final AiPlacesCubit c = build();
    await c.generate();

    now = now.add(const Duration(hours: 7));
    await c.attach(origin);

    expect(c.state.status, AiPlacesStatus.idle);
    await c.close();
  });

  test('đang ở trạng thái lỗi: mở lại sẽ xóa lỗi để thấy nút gợi ý', () async {
    get.failFresh = true;
    final AiPlacesCubit c = build();
    await c.generate();
    expect(c.state.status, AiPlacesStatus.failure);

    await c.attach(origin);

    expect(c.state.status, AiPlacesStatus.idle);
    expect(c.state.errorMessage, isNull);
    await c.close();
  });

  test('giữ bán kính người dùng đã chọn khi mở lại', () async {
    get.fresh = <AiSuggestion>[suggestion('a')];
    final AiPlacesCubit c = build()..setRadius(500);
    await c.generate();

    await c.attach(farAway); 

    expect(c.state.radiusM, 500);
    await c.close();
  });
}