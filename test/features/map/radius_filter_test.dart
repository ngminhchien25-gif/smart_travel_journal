// test/features/map/radius_filter_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/map_journal/domain/radius_filter.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/cubit/radius_filter_cubit.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/widgets/radius_filter_bar.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';

const double mPerDeg = 111320.0;

LatLng north(double meters) => LatLng(10.0 + meters / mPerDeg, 106.7);

PlaceDistance place(
  String id,
  double meters, {
  NoteCategory category = NoteCategory.cafe,
}) => PlaceDistance(
  place: Place(
    id: id,
    name: 'P$id',
    category: category,
    position: north(meters),
    fetchedAt: DateTime.utc(2026, 10, 30),
  ),
  distanceM: meters,
);

List<String> ids(List<PlaceDistance> l) => <String>[
  for (final PlaceDistance p in l) p.place.id,
];

void main() {
  group('snapRadius', () {
    test('làm tròn về bậc gần nhất', () {
      expect(snapRadius(120), 100);
      expect(snapRadius(160), 200);
      expect(snapRadius(480), 500);
      expect(snapRadius(1400), 1000);
    });

    test('cách đều hai bậc thì lấy bậc nhỏ hơn', () {
      expect(snapRadius(250), 200);
      expect(snapRadius(4000), 3000);
    });

    test('ngoài phạm vi: kẹp vào bậc đầu hoặc cuối', () {
      expect(snapRadius(0), 100);
      expect(snapRadius(99999), 5000);
    });
  });

  test('formatRadius: mét dưới 1000, km từ 1000, dấu phẩy thập phân', () {
    expect(formatRadius(100), '100 m');
    expect(formatRadius(500), '500 m');
    expect(formatRadius(1000), '1 km');
    expect(formatRadius(5000), '5 km');
    expect(formatRadius(1500), '1,5 km');
  });

  group('filterByRadius', () {
    final LatLng center = north(0);
    final List<LatLng> pts = <LatLng>[
      north(0),
      north(100),
      north(400),
      north(600),
      north(3000),
    ];

    test('chỉ giữ phần tử trong bán kính', () {
      expect(
        filterByRadius<LatLng>(pts, (LatLng p) => p, center, 500),
        <LatLng>[north(0), north(100), north(400)],
      );
    });

    test('bán kính lớn hơn: giữ nhiều hơn', () {
      expect(
        filterByRadius<LatLng>(pts, (LatLng p) => p, center, 1000),
        hasLength(4),
      );
      expect(
        filterByRadius<LatLng>(pts, (LatLng p) => p, center, 5000),
        hasLength(5),
      );
    });

    test('danh sách rỗng: kết quả rỗng', () {
      expect(
        filterByRadius<LatLng>(const <LatLng>[], (LatLng p) => p, center, 500),
        isEmpty,
      );
    });
  });

  group('selectPlacesToShow', () {
    final LatLng center = north(0);
    test('nơi thuộc nhóm "khác" (ngân hàng, trường học...) không được vẽ', () {
      final List<PlaceDistance> r = selectPlacesToShow(
        places: <PlaceDistance>[
          place('a', 100, category: NoteCategory.cafe),
          place('b', 50, category: NoteCategory.other),
        ],
        center: center,
        radiusM: 500,
        notePositions: const <LatLng>[],
      );

      expect(ids(r), <String>['a']);
    });
    test('chỉ giữ địa điểm trong bán kính, gần nhất trước', () {
      final List<PlaceDistance> r = selectPlacesToShow(
        places: <PlaceDistance>[
          place('c', 400),
          place('a', 100),
          place('x', 900),
          place('b', 250),
        ],
        center: center,
        radiusM: 500,
        notePositions: const <LatLng>[],
      );

      expect(ids(r), <String>['a', 'b', 'c']);
    });

    test(
      'khoảng cách được tính lại từ tâm hiện tại, không dùng khoảng cách cũ',
      () {
        final List<PlaceDistance> r = selectPlacesToShow(
          places: <PlaceDistance>[place('a', 100)], // distanceM cũ = 100
          center: north(60),
          radiusM: 500,
          notePositions: const <LatLng>[],
        );

        expect(r.single.distanceM, closeTo(40, 1));
      },
    );

    test('bỏ địa điểm đã có ghi chú ngay cạnh (trong 25 m)', () {
      final List<PlaceDistance> r = selectPlacesToShow(
        places: <PlaceDistance>[place('a', 100), place('b', 200)],
        center: center,
        radiusM: 500,
        notePositions: <LatLng>[north(110)], // cách 'a' 10 m
      );

      expect(ids(r), <String>['b']);
    });

    test('ghi chú xa hơn 25 m thì địa điểm vẫn được giữ', () {
      final List<PlaceDistance> r = selectPlacesToShow(
        places: <PlaceDistance>[place('a', 100)],
        center: center,
        radiusM: 500,
        notePositions: <LatLng>[north(160)],
      );

      expect(ids(r), <String>['a']);
    });

    test('áp dụng bộ lọc danh mục', () {
      final List<PlaceDistance> r = selectPlacesToShow(
        places: <PlaceDistance>[
          place('a', 100, category: NoteCategory.cafe),
          place('b', 200, category: NoteCategory.food),
        ],
        center: center,
        radiusM: 500,
        notePositions: const <LatLng>[],
        categoryAllowed: (Place p) => p.category == NoteCategory.food,
      );

      expect(ids(r), <String>['b']);
    });

    test('không có địa điểm: rỗng', () {
      expect(
        selectPlacesToShow(
          places: const <PlaceDistance>[],
          center: center,
          radiusM: 500,
          notePositions: const <LatLng>[],
        ),
        isEmpty,
      );
    });
  });

  group('RadiusFilterCubit', () {
    test('mặc định: tắt, 500 m, hiện cả ghi chú và địa điểm', () {
      const RadiusFilterState s = RadiusFilterState();

      expect(RadiusFilterCubit().state, s);
      expect(s.enabled, isFalse);
      expect(s.radiusM, 500);
      expect(s.showNotes, isTrue);
      expect(s.showPlaces, isTrue);
    });

    test('toggle bật rồi tắt, giữ nguyên bán kính', () {
      final RadiusFilterCubit c = RadiusFilterCubit()..setRadius(2000);

      c.toggle();
      expect(c.state.enabled, isTrue);
      c.toggle();
      expect(c.state.enabled, isFalse);
      expect(c.state.radiusM, 2000);
    });

    test('setRadius làm tròn về bậc', () {
      expect((RadiusFilterCubit()..setRadius(740)).state.radiusM, 500);
    });

    test('tắt ghi chú: còn địa điểm; tắt nốt địa điểm bị bỏ qua', () {
      final RadiusFilterCubit c = RadiusFilterCubit();

      c.toggleNotes();
      expect(c.state.showNotes, isFalse);
      expect(c.state.showPlaces, isTrue);

      c.togglePlaces();
      expect(c.state.showPlaces, isTrue);
    });

    test('tắt địa điểm: còn ghi chú; tắt nốt ghi chú bị bỏ qua', () {
      final RadiusFilterCubit c = RadiusFilterCubit();

      c.togglePlaces();
      expect(c.state.showPlaces, isFalse);

      c.toggleNotes();
      expect(c.state.showNotes, isTrue);
    });

    test('bật lại loại đã tắt', () {
      final RadiusFilterCubit c = RadiusFilterCubit()
        ..toggleNotes()
        ..toggleNotes();

      expect(c.state.showNotes, isTrue);
    });
  });

  group('RadiusFilterBar', () {
    Future<void> pump(
      WidgetTester tester, {
      RadiusFilterState state = const RadiusFilterState(),
      bool hasPosition = true,
      int? notes,
      int? places,
      bool loading = false,
      String? error,
      VoidCallback? onToggle,
      ValueChanged<double>? onRadius,
      VoidCallback? onNotes,
      VoidCallback? onPlaces,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RadiusFilterBar(
                state: state,
                hasPosition: hasPosition,
                noteCount: notes,
                placeCount: places,
                placesLoading: loading,
                placesError: error,
                onToggle: onToggle ?? () {},
                onRadiusChanged: onRadius ?? (double _) {},
                onToggleNotes: onNotes ?? () {},
                onTogglePlaces: onPlaces ?? () {},
              ),
            ),
          ),
        ),
      );
    }

    const RadiusFilterState on = RadiusFilterState(enabled: true);
    testWidgets(
      'hiện ghi công OpenStreetMap khi có địa điểm, ẩn khi chỉ hiện ghi chú',
      (WidgetTester tester) async {
        await pump(tester, state: on, notes: 1, places: 1);
        expect(
          find.byKey(const ValueKey<String>('radius_osm_credit')),
          findsOneWidget,
        );

        await pump(
          tester,
          state: const RadiusFilterState(enabled: true, showPlaces: false),
          notes: 1,
        );
        expect(
          find.byKey(const ValueKey<String>('radius_osm_credit')),
          findsNothing,
        );
      },
    );
    testWidgets('tắt: có công tắc, không có chip và thanh trượt', (
      WidgetTester tester,
    ) async {
      await pump(tester);

      expect(find.text('Lọc theo bán kính'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('radius_chip_notes')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey<String>('radius_slider')), findsNothing);
    });

    testWidgets(
      'bật mà chưa có vị trí: báo chưa lọc được, không có thanh trượt',
      (WidgetTester tester) async {
        await pump(tester, state: on, hasPosition: false);

        expect(
          find.text('Chưa có vị trí của bạn nên chưa lọc được.'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('radius_slider')),
          findsNothing,
        );
      },
    );

    testWidgets('bật: hai chip, thanh trượt, số ghi chú và địa điểm', (
      WidgetTester tester,
    ) async {
      await pump(tester, state: on, notes: 7, places: 23);

      expect(
        find.byKey(const ValueKey<String>('radius_chip_notes')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('radius_chip_places')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('radius_slider')),
        findsOneWidget,
      );
      expect(find.text('7 ghi chú · 23 địa điểm trong 500 m'), findsOneWidget);
    });

    testWidgets('tắt chip ghi chú: chỉ còn số địa điểm', (
      WidgetTester tester,
    ) async {
      await pump(
        tester,
        state: const RadiusFilterState(enabled: true, showNotes: false),
        places: 5,
      );

      expect(find.text('5 địa điểm trong 500 m'), findsOneWidget);
    });

    testWidgets('nhiều hơn số dấu tối đa: nói rõ chỉ hiện các điểm gần nhất', (
      WidgetTester tester,
    ) async {
      await pump(tester, state: on, notes: 0, places: kMaxPlaceMarkers + 20);

      expect(
        find.text(
          '0 ghi chú · ${kMaxPlaceMarkers + 20} địa điểm (hiện $kMaxPlaceMarkers gần nhất) trong 500 m',
        ),
        findsOneWidget,
      );
    });

    testWidgets('đang tải địa điểm: hiện chỉ báo, chưa ghi "0 địa điểm"', (
      WidgetTester tester,
    ) async {
      await pump(tester, state: on, notes: 2, places: 0, loading: true);

      expect(
        find.byKey(const ValueKey<String>('radius_places_loading')),
        findsOneWidget,
      );
      expect(find.text('2 ghi chú trong 500 m'), findsOneWidget);
    });

    testWidgets('lỗi tải địa điểm: hiện thông báo', (
      WidgetTester tester,
    ) async {
      await pump(
        tester,
        state: on,
        notes: 1,
        places: 0,
        error: 'Không kết nối được máy chủ',
      );

      expect(
        find.byKey(const ValueKey<String>('radius_places_error')),
        findsOneWidget,
      );
      expect(find.text('Không kết nối được máy chủ'), findsOneWidget);
    });

    testWidgets('bán kính lớn hơn 2 km: nhắc OSM chỉ trả một phần địa điểm', (
      WidgetTester tester,
    ) async {
      await pump(
        tester,
        state: const RadiusFilterState(enabled: true, radiusM: 3000),
        notes: 0,
        places: 10,
      );

      expect(
        find.byKey(const ValueKey<String>('radius_places_note')),
        findsOneWidget,
      );
    });

    testWidgets('bán kính nhỏ: không có lời nhắc đó', (
      WidgetTester tester,
    ) async {
      await pump(tester, state: on, notes: 0, places: 10);

      expect(
        find.byKey(const ValueKey<String>('radius_places_note')),
        findsNothing,
      );
    });

    testWidgets('chạm công tắc và hai chip gọi đúng hàm', (
      WidgetTester tester,
    ) async {
      int toggles = 0, notes = 0, places = 0;
      await pump(
        tester,
        state: on,
        notes: 1,
        places: 1,
        onToggle: () => toggles++,
        onNotes: () => notes++,
        onPlaces: () => places++,
      );

      await tester.tap(find.byKey(const ValueKey<String>('radius_switch')));
      await tester.tap(find.byKey(const ValueKey<String>('radius_chip_notes')));
      await tester.tap(
        find.byKey(const ValueKey<String>('radius_chip_places')),
      );

      expect(<int>[toggles, notes, places], <int>[1, 1, 1]);
    });

    testWidgets('kéo thanh trượt trả về một bậc hợp lệ', (
      WidgetTester tester,
    ) async {
      double? received;
      await pump(
        tester,
        state: on,
        notes: 1,
        places: 1,
        onRadius: (double v) => received = v,
      );

      await tester.drag(
        find.byKey(const ValueKey<String>('radius_slider')),
        const Offset(120, 0),
      );

      expect(received, isNotNull);
      expect(kRadiusSteps, contains(received));
      expect(received, greaterThan(500));
    });
  });
}
