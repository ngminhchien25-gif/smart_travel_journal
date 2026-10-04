import 'dart:convert';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/features/map_journal/domain/entities/geo_position.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/location_cubit.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/location_state.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/screens/map_screen.dart';

class MockLocationCubit extends MockCubit<LocationState>
    implements LocationCubit {}

/// Ảnh PNG trong suốt 1x1, thay cho tile mạng.
final MemoryImage _blankTile = MemoryImage(base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
));

class FakeTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _blankTile;
}

void main() {
  late MockLocationCubit cubit;

  final GeoPosition userPos = GeoPosition(
  latitude: 10.7769,
  longitude: 106.7009,
  accuracyMeters: 20,
  timestamp: DateTime.utc(2026, 10, 4, 6),
);

  setUp(() {
    cubit = MockLocationCubit();
    when(() => cubit.recenter()).thenAnswer((_) async {});
    when(() => cubit.locate()).thenAnswer((_) async {});
    when(() => cubit.markCentered()).thenReturn(null);
    when(() => cubit.setFollowUser(follow: any(named: 'follow')))
        .thenReturn(null);
  });

  Future<void> pumpMap(WidgetTester tester, LocationState state) async {
    whenListen(cubit, const Stream<LocationState>.empty(), initialState: state);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<LocationCubit>.value(
          value: cubit,
          child: MapScreen(tileProvider: FakeTileProvider()),
        ),
      ),
    );
    await tester.pump(); // onMapReady chạy ở frame đầu
  }

  testWidgets('render FlutterMap + TileLayer + attribution', (tester) async {
    await pumpMap(tester, LocationState(position: userPos));

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(TileLayer), findsOneWidget);
    expect(find.byType(RichAttributionWidget), findsOneWidget);
  });

  testWidgets('TileLayer dùng CARTO và có tileProvider', (tester) async {
  await pumpMap(tester, LocationState(position: userPos));

  final TileLayer layer = tester.widget<TileLayer>(find.byType(TileLayer));
  expect(layer.urlTemplate, contains('api.maptiler.com'));
  expect(layer.urlTemplate, contains('{z}/{x}/{y}'));
  expect(layer.subdomains, containsAll(<String>['a', 'b', 'c', 'd']));
  expect(layer.tileProvider, isA<FakeTileProvider>());
});

  testWidgets('chưa có vị trí: không có chấm/vòng sai số người dùng',
    (tester) async {
  await pumpMap(tester, const LocationState());

  final Iterable<CircleLayer<Object>> circleLayers =
      tester.widgetList<CircleLayer<Object>>(find.byType(CircleLayer<Object>));
  for (final CircleLayer<Object> layer in circleLayers) {
    expect(layer.circles, isEmpty);
  }

  final Iterable<MarkerLayer> markerLayers =
      tester.widgetList<MarkerLayer>(find.byType(MarkerLayer));
  for (final MarkerLayer layer in markerLayers) {
    expect(layer.markers, isEmpty);
  }
});

  testWidgets('có vị trí: vẽ vòng sai số và chấm người dùng', (tester) async {
  await pumpMap(tester, LocationState(position: userPos));

  final CircleLayer<Object> circle = tester
      .widgetList<CircleLayer<Object>>(find.byType(CircleLayer<Object>))
      .firstWhere((l) => l.circles.isNotEmpty);
  expect(circle.circles.single.radius, 20);
  expect(circle.circles.single.useRadiusInMeter, isTrue);

  final MarkerLayer marker = tester
      .widgetList<MarkerLayer>(find.byType(MarkerLayer))
      .firstWhere((l) => l.markers.isNotEmpty);
  expect(marker.markers.single.point.latitude, closeTo(10.7769, 1e-4));
});

  testWidgets('camera khởi tạo đúng vị trí người dùng', (tester) async {
    await pumpMap(tester, LocationState(position: userPos));

    final MapController? controller =
        tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController;
    expect(controller, isNotNull);
    expect(controller!.camera.center.latitude, closeTo(10.7769, 1e-4));
    expect(controller.camera.center.longitude, closeTo(106.7009, 1e-4));
  });

  testWidgets('nút vị trí gọi recenter()', (tester) async {
    await pumpMap(tester, LocationState(position: userPos));

    await tester.tap(find.byType(FloatingActionButton));
    verify(() => cubit.recenter()).called(1);
  });

  testWidgets('kéo bản đồ tắt chế độ follow', (tester) async {
    await pumpMap(tester, LocationState(position: userPos));

    await tester.drag(find.byType(FlutterMap), const Offset(120, 0));
    await tester.pump();

    verify(() => cubit.setFollowUser(follow: false)).called(greaterThan(0));
  });
}