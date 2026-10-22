// test/features/map/map_screen_recommendation_test.dart
import 'dart:convert';
import '../../helpers/directions_test_providers.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import '../../helpers/auth_sync_test_providers.dart';
import 'package:smart_travel_journal/features/journey/presentation/bloc/journey_bloc.dart';
import 'package:smart_travel_journal/features/journey/presentation/bloc/journey_event.dart';
import 'package:smart_travel_journal/features/journey/presentation/bloc/journey_state.dart';
import 'package:smart_travel_journal/features/map_journal/domain/entities/geo_position.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/location_cubit.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/location_state.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/screens/map_screen.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_cubit.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_state.dart';

class MockLocationCubit extends MockCubit<LocationState>
    implements LocationCubit {}

class MockNotesCubit extends MockCubit<NotesState> implements NotesCubit {}

class MockJourneyBloc extends MockBloc<JourneyEvent, JourneyState>
    implements JourneyBloc {}

/// Ảnh PNG trong suốt 1x1, thay cho tile mạng.
final MemoryImage _blankTile = MemoryImage(base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
));

class _FakeTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _blankTile;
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

  setUp(() {
    locationCubit = MockLocationCubit();
    when(() => locationCubit.markCentered()).thenReturn(null);
    when(() => locationCubit.setFollowUser(follow: any(named: 'follow')))
        .thenReturn(null);
    notesCubit = MockNotesCubit();
    journeyBloc = MockJourneyBloc();
  });

  Future<void> pumpMap(WidgetTester tester, LocationState state) async {
    whenListen(locationCubit, const Stream<LocationState>.empty(),
        initialState: state);
    whenListen(notesCubit, const Stream<NotesState>.empty(),
        initialState: const NotesState());
    whenListen(journeyBloc, const Stream<JourneyState>.empty(),
        initialState: const JourneyState());

    await tester.pumpWidget(MaterialApp(
      home: MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<LocationCubit>.value(value: locationCubit),
          BlocProvider<NotesCubit>.value(value: notesCubit),
          BlocProvider<JourneyBloc>.value(value: journeyBloc),
          ...authSyncProviders(),
          directionsProvider(),
        ],
        child: MapScreen(tileProvider: _FakeTileProvider()),
      ),
    ));
    await tester.pump();
  }

  testWidgets('có vị trí: hiện nút "Gợi ý quanh đây"', (tester) async {
    await pumpMap(tester, LocationState(position: userPos));
    expect(find.byTooltip('Gợi ý quanh đây'), findsOneWidget);
  });

  testWidgets('chưa có vị trí: không có nút gợi ý (không có gốc để tìm quanh)',
      (tester) async {
    await pumpMap(tester, const LocationState());
    expect(find.byTooltip('Gợi ý quanh đây'), findsNothing);
  });
}