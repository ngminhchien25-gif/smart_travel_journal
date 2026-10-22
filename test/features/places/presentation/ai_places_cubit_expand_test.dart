import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/usecases/get_ai_suggestions.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/ai_places_cubit.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/ai_places_state.dart';

class FakeSuggestion extends Fake implements AiSuggestion {}

class FakeGet extends Fake implements GetAiSuggestions {
  FakeGet(this.byRadius);

  final Map<double, Either<Failure, List<AiSuggestion>>> byRadius;
  final List<double> calls = <double>[];

  @override
  Future<Either<Failure, List<AiSuggestion>>> call(GetAiSuggestionsParams p) async {
    calls.add(p.radiusM);
    return byRadius[p.radiusM] ??
        const Right<Failure, List<AiSuggestion>>(<AiSuggestion>[]);
  }
}

Either<Failure, List<AiSuggestion>> one() =>
    Right<Failure, List<AiSuggestion>>(<AiSuggestion>[FakeSuggestion()]);

AiPlacesCubit build(FakeGet get, {bool autoExpand = true}) => AiPlacesCubit(
      getAiSuggestions: get,
      origin: const LatLng(10.853, 106.640),
      autoExpand: autoExpand,
    );

void main() {
  test('rỗng ở 500 m và 1 km, có ở 2 km: mở rộng lên 2 km và ghi nhận bán kính gốc', () async {
    final FakeGet get = FakeGet(<double, Either<Failure, List<AiSuggestion>>>{2000: one()});
    final AiPlacesCubit c = build(get)..setRadius(500);

    await c.generate();

    expect(get.calls, <double>[500, 1000, 2000]);
    expect(c.state.status, AiPlacesStatus.success);
    expect(c.state.items.length, 1);
    expect(c.state.radiusM, 2000);
    expect(c.state.expandedFromM, 500);
    await c.close();
  });

  test('có kết quả ngay ở bán kính đã chọn: không mở rộng', () async {
    final FakeGet get = FakeGet(<double, Either<Failure, List<AiSuggestion>>>{1000: one()});
    final AiPlacesCubit c = build(get);

    await c.generate();

    expect(get.calls, <double>[1000]);
    expect(c.state.radiusM, 1000);
    expect(c.state.expandedFromM, isNull);
    await c.close();
  });

  test('mọi bậc đều rỗng: dừng ở bậc cuối và báo rỗng', () async {
    final FakeGet get = FakeGet(<double, Either<Failure, List<AiSuggestion>>>{});
    final AiPlacesCubit c = build(get)..setRadius(500);

    await c.generate();

    expect(get.calls, <double>[500, 1000, 2000]);
    expect(c.state.status, AiPlacesStatus.success);
    expect(c.state.items, isEmpty);
    expect(c.state.radiusM, 2000);
    await c.close();
  });

  test('lỗi giữa chừng: dừng, báo lỗi, giữ bán kính người dùng chọn', () async {
    final FakeGet get = FakeGet(<double, Either<Failure, List<AiSuggestion>>>{
      1000: const Left<Failure, List<AiSuggestion>>(ServerFailure('Mất mạng')),
    });
    final AiPlacesCubit c = build(get)..setRadius(500);

    await c.generate();

    expect(get.calls, <double>[500, 1000]);
    expect(c.state.status, AiPlacesStatus.failure);
    expect(c.state.errorMessage, 'Mất mạng');
    expect(c.state.radiusM, 500);
    await c.close();
  });

  test('autoExpand tắt (mặc định): rỗng thì giữ nguyên, một lần gọi', () async {
    final FakeGet get = FakeGet(<double, Either<Failure, List<AiSuggestion>>>{2000: one()});
    final AiPlacesCubit c = build(get, autoExpand: false)..setRadius(500);

    await c.generate();

    expect(get.calls, <double>[500]);
    expect(c.state.items, isEmpty);
    await c.close();
  });

  test('đổi bán kính thủ công xóa dấu vết mở rộng', () async {
    final FakeGet get = FakeGet(<double, Either<Failure, List<AiSuggestion>>>{2000: one()});
    final AiPlacesCubit c = build(get)..setRadius(500);
    await c.generate();
    expect(c.state.expandedFromM, 500);

    c.setRadius(1000);

    expect(c.state.expandedFromM, isNull);
    expect(c.state.status, AiPlacesStatus.idle);
    await c.close();
  });
}