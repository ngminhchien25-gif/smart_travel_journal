import 'dart:convert';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/journey/presentation/cubit/journeys_cubit.dart';
import 'package:smart_travel_journal/features/journey/presentation/cubit/journeys_state.dart';
import 'package:smart_travel_journal/features/journey/presentation/screens/journey_detail_screen.dart';
import 'package:smart_travel_journal/features/journey/presentation/screens/journey_list_screen.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_cubit.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_state.dart';

class MockNotesCubit extends MockCubit<NotesState> implements NotesCubit {}
class MockJourneysCubit extends MockCubit<JourneysState> implements JourneysCubit {}

final MemoryImage _blankTile = MemoryImage(base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
));

class FakeTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _blankTile;
}

final DateTime _t0 = DateTime.utc(2026, 10, 5, 8);

TrackPoint tp(double lat, double lng, {int min = 0}) => TrackPoint(
      position: LatLng(lat, lng),
      accuracyM: 5,
      timestamp: _t0.add(Duration(minutes: min)),
    );

Journey buildJourney({String id = 'j1', String name = 'Đi Đà Lạt'}) => Journey(
      id: id,
      name: name,
      startedAt: _t0,
      endedAt: _t0.add(const Duration(minutes: 90)),
      distanceM: 1250,
      points: <TrackPoint>[
        tp(10.7769, 106.7009),
        tp(10.7790, 106.7030, min: 30),
        tp(10.7810, 106.7050, min: 90),
      ],
    );

Note buildNote({String id = 'n1', String? journeyId = 'j1', String title = 'Cà phê muối'}) {
  return Note(
    id: id,
    title: title,
    category: NoteCategory.cafe,
    position: const LatLng(10.7790, 106.7030),
    journeyId: journeyId,
    createdAt: _t0.add(const Duration(minutes: 30)),
    updatedAt: _t0.add(const Duration(minutes: 30)),
  );
}

void main() {
  group('JourneyDetailScreen', () {
    late MockNotesCubit notesCubit;

    setUp(() => notesCubit = MockNotesCubit());

    Future<void> pumpDetail(
      WidgetTester tester, {
      List<Note> notes = const <Note>[],
    }) async {
      whenListen(
        notesCubit,
        const Stream<NotesState>.empty(),
        initialState: NotesState(status: NotesStatus.success, notes: notes),
      );
      await tester.pumpWidget(MaterialApp(
        home: BlocProvider<NotesCubit>.value(
          value: notesCubit,
          child: JourneyDetailScreen(
            journey: buildJourney(),
            tileProvider: FakeTileProvider(),
          ),
        ),
      ));
      await tester.pump();
    }

    testWidgets('vẽ bản đồ và đường đi của hành trình', (tester) async {
      await pumpDetail(tester);

      expect(find.byType(FlutterMap), findsOneWidget);
      final PolylineLayer layer =
          tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(layer.polylines.single.points, hasLength(3));
    });

    testWidgets('tiêu đề và tóm tắt hành trình', (tester) async {
      await pumpDetail(tester, notes: <Note>[buildNote()]);

      expect(find.text('Đi Đà Lạt'), findsOneWidget);
      expect(find.text('1,25 km'), findsOneWidget);
      expect(find.text('1 giờ 30 phút'), findsOneWidget);
      expect(find.text('3 điểm'), findsOneWidget);
      expect(find.text('1 ghi chú'), findsOneWidget);
    });

    testWidgets('dòng thời gian: bắt đầu, ghi chú, kết thúc theo thứ tự',
        (tester) async {
      await pumpDetail(tester, notes: <Note>[buildNote()]);

      final double start = tester.getTopLeft(find.text('Bắt đầu')).dy;
      final double note = tester.getTopLeft(find.text('Cà phê muối')).dy;
      final double end = tester.getTopLeft(find.text('Kết thúc')).dy;
      expect(start, lessThan(note));
      expect(note, lessThan(end));
    });

    testWidgets('không hiện ghi chú của hành trình khác', (tester) async {
      await pumpDetail(tester, notes: <Note>[
        buildNote(id: 'x', journeyId: 'j2', title: 'Của hành trình khác'),
      ]);

      expect(find.text('Của hành trình khác'), findsNothing);
      expect(find.text('0 ghi chú'), findsOneWidget);
    });

    testWidgets('chạm mục thời gian: bản đồ bay tới vị trí của mục', (tester) async {
      await pumpDetail(tester, notes: <Note>[buildNote()]);

      await tester.tap(find.text('Cà phê muối'));
      await tester.pumpAndSettle();

      final MapController controller =
          tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!;
      expect(controller.camera.center.latitude, closeTo(10.7790, 1e-4));
      expect(controller.camera.center.longitude, closeTo(106.7030, 1e-4));
      expect(controller.camera.zoom, greaterThanOrEqualTo(16));
    });

    testWidgets('chạm ghim ghi chú trên bản đồ: mục tương ứng được chọn',
        (tester) async {
      await pumpDetail(tester, notes: <Note>[buildNote()]);

      ListTile entry(int i) => tester.widget<ListTile>(
          find.byKey(ValueKey<String>('timeline_entry_$i')));
      expect(entry(1).selected, isFalse);

      await tester.tap(find.byKey(const ValueKey<String>('note_pin_n1')));
      await tester.pumpAndSettle();

      expect(entry(1).selected, isTrue);
      expect(entry(0).selected, isFalse);
    });
  });

  group('JourneyListScreen', () {
    late MockJourneysCubit cubit;

    setUp(() {
      cubit = MockJourneysCubit();
      when(() => cubit.load()).thenAnswer((_) async {});
      when(() => cubit.delete(any())).thenAnswer((_) async => null);
    });

    Future<void> pumpList(WidgetTester tester, JourneysState state) async {
      whenListen(cubit, const Stream<JourneysState>.empty(), initialState: state);
      await tester.pumpWidget(MaterialApp(
        home: BlocProvider<JourneysCubit>.value(
          value: cubit,
          child: const JourneyListScreen(),
        ),
      ));
      await tester.pump();
    }

    testWidgets('đang tải: hiện vòng xoay', (tester) async {
      await pumpList(tester, const JourneysState());
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('rỗng: hiện hướng dẫn', (tester) async {
      await pumpList(tester, const JourneysState(status: JourneysStatus.success));
      expect(find.textContaining('Chưa có hành trình nào'), findsOneWidget);
    });

    testWidgets('có dữ liệu: hiện tên, quãng đường và thời lượng', (tester) async {
      await pumpList(
        tester,
        JourneysState(
          status: JourneysStatus.success,
          journeys: <Journey>[buildJourney()],
        ),
      );

      expect(find.text('Đi Đà Lạt'), findsOneWidget);
      expect(find.textContaining('1,25 km'), findsOneWidget);
      expect(find.textContaining('1 giờ 30 phút'), findsOneWidget);
    });

    testWidgets('lỗi: hiện thông báo và nút thử lại gọi load()', (tester) async {
      await pumpList(
        tester,
        const JourneysState(
          status: JourneysStatus.failure,
          errorMessage: 'Không tải được',
        ),
      );
      expect(find.text('Không tải được'), findsOneWidget);

      await tester.tap(find.text('Thử lại'));
      verify(() => cubit.load()).called(1);
    });

    testWidgets('xóa: phải xác nhận rồi mới gọi delete', (tester) async {
      await pumpList(
        tester,
        JourneysState(
          status: JourneysStatus.success,
          journeys: <Journey>[buildJourney()],
        ),
      );

      await tester.tap(find.byTooltip('Xóa hành trình'));
      await tester.pumpAndSettle();
      verifyNever(() => cubit.delete(any()));

      await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
      await tester.pumpAndSettle();
      verify(() => cubit.delete('j1')).called(1);
    });

    testWidgets('xóa rồi bấm Hủy: không gọi delete', (tester) async {
      await pumpList(
        tester,
        JourneysState(
          status: JourneysStatus.success,
          journeys: <Journey>[buildJourney()],
        ),
      );

      await tester.tap(find.byTooltip('Xóa hành trình'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();

      verifyNever(() => cubit.delete(any()));
    });
  });
}