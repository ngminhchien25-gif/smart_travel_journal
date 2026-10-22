import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/directions/domain/entities/route_info.dart';
import 'package:smart_travel_journal/features/directions/domain/repositories/origin_provider.dart';
import 'package:smart_travel_journal/features/directions/domain/usecases/get_route.dart';
import 'package:smart_travel_journal/features/directions/presentation/cubit/directions_cubit.dart';
import 'package:smart_travel_journal/features/directions/presentation/cubit/directions_state.dart';

const LatLng here = LatLng(10.85, 106.64);
const LatLng shop = LatLng(10.86, 106.65);
const LatLng park = LatLng(10.87, 106.66);
const RouteInfo sample =
    RouteInfo(points: <LatLng>[here, shop], distanceM: 1500, durationS: 1100);

class FakeOrigin implements OriginProvider {
  LatLng? position = here;

  @override
  Future<LatLng?> currentPosition() async => position;
}

class FakeGetRoute extends Fake implements GetRoute {
  Either<Failure, RouteInfo> result = const Right<Failure, RouteInfo>(sample);
  Completer<void>? gate;
  final List<TravelMode> modes = <TravelMode>[];

  @override
  Future<Either<Failure, RouteInfo>> call(GetRouteParams p) async {
    modes.add(p.mode);
    await gate?.future;
    return result;
  }
}

void main() {
  late FakeOrigin origin;
  late FakeGetRoute getRoute;
  late DirectionsCubit cubit;

  setUp(() {
    origin = FakeOrigin();
    getRoute = FakeGetRoute();
    cubit = DirectionsCubit(getRoute: getRoute, origin: origin);
  });

  tearDown(() => cubit.close());

  test('thành công: loading rồi success, có tuyến và điểm đến', () async {
    final List<DirectionsStatus> seen = <DirectionsStatus>[];
    final StreamSubscription<DirectionsState> sub =
        cubit.stream.listen((DirectionsState s) => seen.add(s.status));

    await cubit.routeTo(shop, name: 'Quán A');
    await pumpEventQueue();
    await sub.cancel();

    expect(seen, <DirectionsStatus>[DirectionsStatus.loading, DirectionsStatus.success]);
    expect(cubit.state.route, sample);
    expect(cubit.state.destination, shop);
    expect(cubit.state.destinationName, 'Quán A');
  });

  test('không xác định được vị trí: báo lỗi, không gọi định tuyến', () async {
    origin.position = null;
    await cubit.routeTo(shop, name: 'A');
    expect(cubit.state.status, DirectionsStatus.failure);
    expect(cubit.state.errorMessage, contains('vị trí'));
    expect(getRoute.modes, isEmpty);
  });

  test('định tuyến lỗi: giữ điểm đến, hiện thông báo', () async {
    getRoute.result = const Left<Failure, RouteInfo>(ServerFailure('Máy chủ bận'));
    await cubit.routeTo(shop, name: 'A');
    expect(cubit.state.status, DirectionsStatus.failure);
    expect(cubit.state.errorMessage, 'Máy chủ bận');
    expect(cubit.state.destination, shop);
  });

  test('đổi phương tiện: tính lại tới cùng điểm đến', () async {
    await cubit.routeTo(shop, name: 'A');
    await cubit.setMode(TravelMode.driving);

    expect(getRoute.modes, <TravelMode>[TravelMode.walking, TravelMode.driving]);
    expect(cubit.state.mode, TravelMode.driving);
    expect(cubit.state.destination, shop);
  });

  test('chọn lại đúng phương tiện đang dùng: không tính lại', () async {
    await cubit.routeTo(shop, name: 'A');
    await cubit.setMode(TravelMode.walking);
    expect(getRoute.modes.length, 1);
  });

  test('clear: về trạng thái nghỉ nhưng giữ phương tiện đã chọn', () async {
    await cubit.routeTo(shop, name: 'A', mode: TravelMode.motorbike);
    cubit.clear();

    expect(cubit.state.status, DirectionsStatus.idle);
    expect(cubit.state.route, isNull);
    expect(cubit.state.mode, TravelMode.motorbike);
  });

  test('yêu cầu mới thay thế yêu cầu cũ: kết quả cũ đến muộn bị bỏ', () async {
    getRoute.gate = Completer<void>();
    final Future<void> first = cubit.routeTo(shop, name: 'A');
    final Future<void> second = cubit.routeTo(park, name: 'B');
    getRoute.gate!.complete();
    await Future.wait(<Future<void>>[first, second]);

    expect(cubit.state.destination, park);
    expect(cubit.state.destinationName, 'B');
  });
}