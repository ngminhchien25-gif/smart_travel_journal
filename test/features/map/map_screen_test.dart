import 'dart:convert';
import '../../helpers/auth_sync_test_providers.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_travel_journal/features/notes/presentation/widgets/note_cluster_layer.dart';
import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/journey/presentation/bloc/journey_bloc.dart';
import 'package:smart_travel_journal/features/journey/presentation/bloc/journey_event.dart';
import 'package:smart_travel_journal/features/journey/presentation/bloc/journey_state.dart';
import 'package:smart_travel_journal/features/map_journal/domain/entities/geo_position.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/location_cubit.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/location_state.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/screens/map_screen.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/domain/services/note_image_service.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_cubit.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_state.dart';
import '../../helpers/directions_test_providers.dart';
class MockLocationCubit extends MockCubit<LocationState>
    implements LocationCubit {}

class MockNotesCubit extends MockCubit<NotesState> implements NotesCubit {}

class MockJourneyBloc extends MockBloc<JourneyEvent, JourneyState>
    implements JourneyBloc {}

class _NoopImageService implements NoteImageService {
  @override
  Future<Either<Failure, String?>> pick(ImageSourceKind source) async =>
      const Right<Failure, String?>(null);

  @override
  Future<void> delete(String path) async {}
}

final MemoryImage _blankTile = MemoryImage(base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
));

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
  late MockJourneyBloc journeyBloc;

  final GeoPosition userPos = GeoPosition(
    latitude: 10.7769,
    longitude: 106.7009,
    accuracyMeters: 20,
    timestamp: DateTime.utc(2026, 10, 4, 6),
  );

  setUpAll(() {
  registerFallbackValue(NoteCategory.other);
  registerFallbackValue(const JourneyRestoreRequested());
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

    journeyBloc = MockJourneyBloc();
  });

  Future<void> pumpMap(
    WidgetTester tester,
    LocationState locationState, {
    NotesState notesState = const NotesState(),
    JourneyState journeyState = const JourneyState(),
  }) async {
    whenListen(locationCubit, const Stream<LocationState>.empty(),
        initialState: locationState);
    whenListen(notesCubit, const Stream<NotesState>.empty(),
        initialState: notesState);
    whenListen(journeyBloc, const Stream<JourneyState>.empty(),
        initialState: journeyState);

    await tester.pumpWidget(
      MaterialApp(
        home: RepositoryProvider<NoteImageService>.value(
          value: _NoopImageService(),
          child: MultiBlocProvider(
            providers: <BlocProvider<dynamic>>[
              BlocProvider<LocationCubit>.value(value: locationCubit),
              BlocProvider<NotesCubit>.value(value: notesCubit),
              BlocProvider<JourneyBloc>.value(value: journeyBloc),
              ...authSyncProviders(),
              directionsProvider(),
            ],
            child: MapScreen(tileProvider: FakeTileProvider()),
          ),
        ),
      ),
    );
    await tester.pump();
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
        testWidgets('mọi ghi chú được đưa vào lớp gom cụm', (tester) async {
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
              position: const LatLng(10.7799, 106.7009),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final NoteClusterLayer layer =
          tester.widget<NoteClusterLayer>(find.byType(NoteClusterLayer));
      expect(layer.notes.map((Note n) => n.id), <String>['1', '2']);
    });

    testWidgets('bộ lọc danh mục: lớp gom cụm chỉ nhận ghi chú khớp',
        (tester) async {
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
      await tester.pumpAndSettle();

      final NoteClusterLayer layer =
          tester.widget<NoteClusterLayer>(find.byType(NoteClusterLayer));
      expect(layer.notes.map((Note n) => n.id), <String>['2']);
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
      await tester.pumpAndSettle();

      expect(find.text('Ghi chú mới'), findsOneWidget);
      expect(find.text('10.77690, 106.70090'), findsOneWidget);
    });

    testWidgets('chưa có vị trí: không có nút "Ghi chú tại đây"',
        (tester) async {
      await pumpMap(tester, const LocationState());

      expect(find.byTooltip('Ghi chú tại đây'), findsNothing);
      expect(find.byTooltip('Vị trí của tôi'), findsOneWidget);
    });

    testWidgets('nhấn giữ bản đồ mở form tạo ghi chú', (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      await tester.longPress(find.byType(FlutterMap));
      await tester.pumpAndSettle();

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

  group('hành trình', () {
    testWidgets('nút hành trình gửi JourneyStartRequested', (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      await tester.tap(find.byTooltip('Bắt đầu hành trình'));
      await tester.pump();

      verify(() => journeyBloc.add(const JourneyStartRequested())).called(1);
    });

    testWidgets('đang ghi: nút đổi thành "Kết thúc" và gửi JourneyStopRequested',
        (tester) async {
      await pumpMap(
        tester,
        LocationState(position: userPos),
        journeyState: const JourneyState(status: JourneyStatus.recording),
      );

      expect(find.byTooltip('Bắt đầu hành trình'), findsNothing);
      await tester.tap(find.byTooltip('Kết thúc hành trình'));
      await tester.pump();

      verify(() => journeyBloc.add(const JourneyStopRequested())).called(1);
    });

    testWidgets('đang ghi: thẻ trạng thái hiện quãng đường và số điểm',
        (tester) async {
      await pumpMap(
        tester,
        LocationState(position: userPos),
        journeyState: const JourneyState(
          status: JourneyStatus.recording,
          distanceM: 1250,
          pointCount: 42,
        ),
      );

      expect(find.text('Đang ghi'), findsOneWidget);
      expect(find.text('1,25 km'), findsOneWidget);
      expect(find.text('42 điểm'), findsOneWidget);
    });

    testWidgets('không ghi: không có thẻ trạng thái', (tester) async {
      await pumpMap(tester, LocationState(position: userPos));

      expect(find.text('Đang ghi'), findsNothing);
    });

    testWidgets('đang bắt đầu/đang lưu: nút bị vô hiệu hóa', (tester) async {
      await pumpMap(
        tester,
        LocationState(position: userPos),
        journeyState: const JourneyState(status: JourneyStatus.starting),
      );

      await tester.tap(find.byTooltip('Bắt đầu hành trình'));
      await tester.pump();

      verifyNever(() => journeyBloc.add(any()));
    });
  });
}