import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/places/presentation/widgets/place_photo_view.dart';

Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(home: Scaffold(body: Align(alignment: Alignment.topLeft, child: child))),
    );

void main() {
  // Không có PlacePhotosCubit phía trên cây giao diện (ví dụ test giao diện cũ): phải hiện hình thay thế, không ném lỗi.
  testWidgets('không có provider: hiện hình thay thế trong khung mặc định', (WidgetTester tester) async {
    await pump(tester, const PlacePhotoView(placeId: 'a', fallback: Icon(Icons.local_cafe)));

    expect(find.byIcon(Icons.local_cafe), findsOneWidget);
    expect(tester.getSize(find.byType(PlacePhotoView)), const Size(72, 72));
  });

  testWidgets('chiều rộng và cao tùy chọn', (WidgetTester tester) async {
    await pump(tester, const PlacePhotoView(placeId: 'a', fallback: Icon(Icons.local_cafe), width: 200, height: 100));

    expect(tester.getSize(find.byType(PlacePhotoView)), const Size(200, 100));
  });

  testWidgets('collapseWhenEmpty: không chiếm chỗ khi chưa có ảnh', (WidgetTester tester) async {
    await pump(tester, const PlacePhotoView(placeId: 'a', fallback: Icon(Icons.local_cafe), collapseWhenEmpty: true));

    expect(find.byIcon(Icons.local_cafe), findsNothing);
    expect(tester.getSize(find.byType(PlacePhotoView)), Size.zero);
  });

  testWidgets('wrapFallback = false: giữ nguyên kích thước của hình thay thế', (WidgetTester tester) async {
    await pump(tester, const PlacePhotoView(placeId: 'a', fallback: Icon(Icons.local_cafe), wrapFallback: false));

    expect(tester.getSize(find.byType(PlacePhotoView)), const Size(24, 24));
  });
}
