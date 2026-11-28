import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/journey/presentation/widgets/gps_reliability_guide.dart';
import 'package:smart_travel_journal/features/journey/presentation/widgets/keep_screen_on_tile.dart';

import '../../data/services/fake_tracking_prefs.dart';

void main() {
  const String guideTitle = 'Để định vị không bị ngắt';

  Widget host(FakeTrackingPrefs prefs, {bool android = true}) => MaterialApp(
        home: Builder(
          builder: (BuildContext ctx) => TextButton(
            onPressed: () => maybeShowGpsGuide(ctx, loadPrefs: () async => prefs, isAndroid: android),
            child: const Text('go'),
          ),
        ),
      );

  group('maybeShowGpsGuide', () {
    testWidgets('hiện hướng dẫn lần đầu và không hiện lại', (WidgetTester tester) async {
      final FakeTrackingPrefs prefs = FakeTrackingPrefs();
      await tester.pumpWidget(host(prefs));

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text(guideTitle), findsOneWidget);
      expect(prefs.shown, isTrue);

      await tester.tap(find.text('Đã hiểu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text(guideTitle), findsNothing);
    });

    testWidgets('không hiện trên nền tảng khác Android', (WidgetTester tester) async {
      final FakeTrackingPrefs prefs = FakeTrackingPrefs();
      await tester.pumpWidget(host(prefs, android: false));

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(find.text(guideTitle), findsNothing);
      expect(prefs.shown, isFalse);
    });

    testWidgets('kho cài đặt lỗi thì im lặng, không ném lỗi', (WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (BuildContext ctx) => TextButton(
            onPressed: () => maybeShowGpsGuide(ctx, loadPrefs: () async => throw StateError('hỏng'), isAndroid: true),
            child: const Text('go'),
          ),
        ),
      ));

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(find.text(guideTitle), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('KeepScreenOnTile', () {
    testWidgets('hiện công tắc theo giá trị đã lưu và lưu khi gạt', (WidgetTester tester) async {
      final FakeTrackingPrefs prefs = FakeTrackingPrefs();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: KeepScreenOnTile(loadPrefs: () async => prefs)),
      ));
      await tester.pumpAndSettle();

      expect(find.byType(SwitchListTile), findsOneWidget);
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(prefs.keep, isFalse);
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    });

    testWidgets('mặc định (hộp chưa mở, Hive chưa khởi tạo): không hiện gì và không lỗi', (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: KeepScreenOnTile())));
      await tester.pumpAndSettle();

      expect(find.byType(SwitchListTile), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('không mở được kho cài đặt thì không hiện gì', (WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: KeepScreenOnTile(loadPrefs: () async => throw StateError('hỏng'))),
      ));
      await tester.pumpAndSettle();

      expect(find.byType(SwitchListTile), findsNothing);
    });
  });
}
