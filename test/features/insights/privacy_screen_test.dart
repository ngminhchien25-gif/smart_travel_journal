import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/insights/presentation/screens/privacy_screen.dart';

Future<void> pumpTall(WidgetTester tester) async {
  // ListView chỉ dựng phần đang thấy; màn hình test mặc định thấp nên các mục cuối chưa được dựng.
  await tester.binding.setSurfaceSize(const Size(700, 4000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(const MaterialApp(home: PrivacyScreen()));
}

void main() {
  testWidgets('hiện đủ bốn phần và ghi công OpenStreetMap', (
    WidgetTester tester,
  ) async {
    await pumpTall(tester);

    for (final (String title, List<String> _) in PrivacyScreen.sections) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.textContaining('© OpenStreetMap contributors'), findsOneWidget);
  });

  testWidgets('nói rõ AI không nhận tọa độ', (WidgetTester tester) async {
    await pumpTall(tester);

    expect(find.textContaining('Không gửi tọa độ'), findsNWidgets(2));
  });

  test('mọi mục đều có nội dung', () {
    for (final (String _, List<String> items) in PrivacyScreen.sections) {
      expect(items, isNotEmpty);
      expect(items.every((String s) => s.trim().isNotEmpty), isTrue);
    }
  });
}
