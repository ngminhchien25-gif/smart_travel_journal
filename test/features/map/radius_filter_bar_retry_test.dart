import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/map_journal/presentation/cubit/radius_filter_cubit.dart';
import 'package:smart_travel_journal/features/map_journal/presentation/widgets/radius_filter_bar.dart';

void main() {
  Future<void> pump(WidgetTester tester, {VoidCallback? onRetry}) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RadiusFilterBar(
              state: const RadiusFilterState(enabled: true),
              hasPosition: true,
              noteCount: 0,
              placeCount: 0,
              placesLoading: false,
              placesError: 'Máy chủ dữ liệu địa điểm đang bận, thử lại sau',
              onToggle: () {},
              onRadiusChanged: (double _) {},
              onToggleNotes: () {},
              onTogglePlaces: () {},
              onRetryPlaces: onRetry,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('lỗi tải địa điểm: có nút thử lại và bấm được', (
    WidgetTester tester,
  ) async {
    int retries = 0;
    await pump(tester, onRetry: () => retries++);

    await tester.tap(find.byKey(const ValueKey<String>('radius_places_retry')));

    expect(retries, 1);
  });

  testWidgets('không truyền onRetryPlaces: không hiện nút', (
    WidgetTester tester,
  ) async {
    await pump(tester);

    expect(
      find.byKey(const ValueKey<String>('radius_places_retry')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('radius_places_error')),
      findsOneWidget,
    );
  });
}
