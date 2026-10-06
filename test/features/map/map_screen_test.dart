import 'dart:convert';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_travel_journal/features/notes/domain/services/note_image_service.dart';
import 'package:smart_travel_journal/features/notes/domain/services/note_image_service.dart' show ImageSourceKind;
import 'package:fpdart/fpdart.dart';
import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/map_journal/domain/entities/geo_position.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/location_cubit.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/location_state.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/screens/map_screen.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_cubit.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_state.dart';

class MockLocationCubit extends MockCubit<LocationState>
    implements LocationCubit {}

class MockNotesCubit extends MockCubit<NotesState> implements NotesCubit {}

final MemoryImage _blankTile = MemoryImage(base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
));
class _NoopImageService implements NoteImageService {
  @override
  Future<Either<Failure, String?>> pick(ImageSourceKind source) async =>
      const Right<Failure, String?>(null);
  @override
  Future<void> delete(String path) async {}
}
class FakeTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _blankTile;
}

Note buildNote({
  String id = 'n1',
  String title = 'Quán cà phê',
  NoteCategory category = NoteCategory.cafe,
  LatLng position = const LatLng(10.7769, 106.7009),
}) {
  final DateTime t = DateTime.utc(2026, 10, 4, 6);
  return Note(
    id: id,
    title: title,
    category: category,
    position: position,
    createdAt: t,
    updatedAt: t,
  );
}

void main() {
  late MockLocationCubit locationCubit;
  late MockNotesCubit notesCubit;

  final GeoPosition userPos = GeoPosition(
    latitude: 10.7769,
    longitude: 106.7009,
    accuracyMeters: 20,
    timestamp: DateTime.utc(2026, 10, 4, 6),
  );

  setUpAll(() {
    registerFallbackValue(NoteCategory.other);
  });

  setUp(() {
    locationCubit = MockLocationCubit();
    when(() => locationCubit.recenter()).thenAnswer((_) async {});
    when(() => locationCubit.locate()).thenAnswer((_) async {});
    when(() => locationCubit.markCentered()).thenReturn(null);
    when(() => locationCubit.setFollowUser(follow: any(named: 'follow')))
        .thenReturn(null);

    notesCubit = MockNotesCubit();
    when(() => notesCubit.setCategoryFilter(any())).thenReturn(null);
  });

  Future<void> pumpMap(
    WidgetTester tester,
    LocationState locationState, {
    NotesState notesState = const NotesState(),
  }) async {
    whenListen(locationCubit, const Stream<LocationState>.empty(),
        initialState: locationState);
    whenListen(notesCubit, const Stream<NotesState>.empty(),
        initialState: notesState);

    await tester.pumpWidget(
      MaterialApp(
        home: RepositoryProvider<NoteImageService>.value(
        value: _NoopImageService(),
        child: MultiBlocProvider(
          providers: <BlocProvider<dynamic>>[
            BlocProvider<LocationCubit>.value(value: locationCubit),
            BlocProvider<NotesCubit>.value(value: notesCubit),
          ],
          child: MapScreen(tileProvider: FakeTileProvider()),
        )
        ),
      ),
    );
    await tester.pump(); // onMapReady chạy ở frame đầu
  }

  group('bản đồ nền', () {
    testWidgets('render FlutterMap + TileLayer + attribution', (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byType(TileLayer), findsOneWidget);
      expect(find.byType(RichAttributionWidget), findsOneWidget);
    });

    testWidgets('TileLayer dùng MapTiler, có placeholder khóa và tileProvider',
        (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      final TileLayer layer = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(layer.urlTemplate, contains('api.maptiler.com'));
      expect(layer.urlTemplate, contains('{z}/{x}/{y}'));
      expect(layer.urlTemplate, contains('{apiKey}'));
      expect(layer.additionalOptions, contains('apiKey'));
      expect(layer.tileProvider, isA<FakeTileProvider>());
    });

    testWidgets('camera khởi tạo đúng vị trí người dùng', (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      final MapController? controller =
          tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController;
      expect(controller, isNotNull);
      expect(controller!.camera.center.latitude, closeTo(10.7769, 1e-4));
      expect(controller.camera.center.longitude, closeTo(106.7009, 1e-4));
    });
  });

  group('vị trí người dùng', () {
    testWidgets('chưa có vị trí: không có chấm/vòng sai số người dùng',
        (tester) async {
      await pumpMap(tester, const LocationState());

      final Iterable<CircleLayer<Object>> circleLayers = tester
          .widgetList<CircleLayer<Object>>(find.byType(CircleLayer<Object>));
      for (final CircleLayer<Object> layer in circleLayers) {
        expect(layer.circles, isEmpty);
      }

      // Lớp marker ghi chú luôn tồn tại nhưng rỗng khi chưa có ghi chú.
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

    testWidgets('nút vị trí gọi recenter()', (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      // Tìm theo tooltip vì có thêm nút nhỏ "Ghi chú tại đây" cùng kiểu.
      await tester.tap(find.byTooltip('Vị trí của tôi'));
      verify(() => locationCubit.recenter()).called(1);
    });

    testWidgets('kéo bản đồ tắt chế độ follow', (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      await tester.drag(find.byType(FlutterMap), const Offset(120, 0));
      await tester.pump();

      verify(() => locationCubit.setFollowUser(follow: false))
          .called(greaterThan(0));
    });
  });

  group('ghi chú trên bản đồ', () {
    testWidgets('mỗi ghi chú hiện một marker', (tester) async {
      await pumpMap(
        tester,
        LocationState(position: userPos),
        notesState: NotesState(
          status: NotesStatus.success,
          notes: <Note>[
            buildNote(id: '1'),
            buildNote(
              id: '2',
              category: NoteCategory.food,
              position: const LatLng(10.7779, 106.7019),
            ),
          ],
        ),
      );

      // Marker người dùng là chấm tròn; marker ghi chú dùng biểu tượng ghim.
      expect(find.byIcon(Icons.location_on), findsNWidgets(2));
    });

    testWidgets('bộ lọc danh mục chỉ hiện ghi chú khớp', (tester) async {
      await pumpMap(
        tester,
        LocationState(position: userPos),
        notesState: NotesState(
          status: NotesStatus.success,
          categoryFilter: NoteCategory.food,
          notes: <Note>[
            buildNote(id: '1', category: NoteCategory.cafe),
            buildNote(id: '2', category: NoteCategory.food),
          ],
        ),
      );

      expect(find.byIcon(Icons.location_on), findsOneWidget);
    });

    testWidgets('chạm marker mở chi tiết ghi chú', (tester) async {
    await pumpMap(
      tester,
      LocationState(position: userPos),
      notesState: NotesState(
      status: NotesStatus.success,
      notes: <Note>[buildNote(title: 'Cà phê muối')],
      ),
    );

      await tester.tap(find.byKey(const ValueKey<String>('note_pin_n1')));
      await tester.pumpAndSettle(); 

      expect(find.text('Cà phê muối'), findsOneWidget);
      expect(find.text('Xóa'), findsOneWidget);
    });

    testWidgets('nút "Ghi chú tại đây" mở form với tọa độ hiện tại',
        (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      await tester.tap(find.byTooltip('Ghi chú tại đây'));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Ghi chú mới'), findsOneWidget);
      expect(find.text('10.77690, 106.70090'), findsOneWidget);
    });

    testWidgets('chưa có vị trí: không có nút "Ghi chú tại đây"',
        (tester) async {
      await pumpMap(tester, const LocationState());

      expect(find.byTooltip('Ghi chú tại đây'), findsNothing);
      // Nút định vị vẫn còn.
      expect(find.byTooltip('Vị trí của tôi'), findsOneWidget);
    });

    testWidgets('nhấn giữ bản đồ mở form tạo ghi chú', (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      await tester.longPress(find.byType(FlutterMap));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Ghi chú mới'), findsOneWidget);
    });
  });

  group('thanh lọc danh mục', () {
    testWidgets('hiện chip "Tất cả" và các danh mục', (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      expect(find.widgetWithText(ChoiceChip, 'Tất cả'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Cà phê'), findsOneWidget);
    });

    testWidgets('chạm chip gọi setCategoryFilter đúng danh mục',
        (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      await tester.tap(find.widgetWithText(ChoiceChip, 'Cà phê'));
      await tester.pump();

      verify(() => notesCubit.setCategoryFilter(NoteCategory.cafe)).called(1);
    });

    testWidgets('chạm "Tất cả" gọi setCategoryFilter(null)', (tester) async {
      await pumpMap(
        tester,
        LocationState(position: userPos),
        notesState: const NotesState(categoryFilter: NoteCategory.food),
      );

      await tester.tap(find.widgetWithText(ChoiceChip, 'Tất cả'));
      await tester.pump();

      verify(() => notesCubit.setCategoryFilter(null)).called(1);
    });
  });
}