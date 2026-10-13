import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/presentation/widgets/note_cluster_layer.dart';

const LatLng center = LatLng(10.7769, 106.7009);
const LatLng north = LatLng(10.7794, 106.7009);
const LatLng south = LatLng(10.7744, 106.7009);

Note note(String id, LatLng pos, {DateTime? updatedAt}) {
  final DateTime t = DateTime.utc(2026, 10, 11);
  return Note(
    id: id,
    title: 'N$id',
    category: NoteCategory.cafe,
    position: pos,
    createdAt: t,
    updatedAt: updatedAt ?? t,
  );
}

Future<void> pumpLayer(
  WidgetTester tester,
  List<Note> notes, {
  void Function(Note)? onTap,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: FlutterMap(
        options: const MapOptions(initialCenter: center, initialZoom: 16),
        children: <Widget>[
          NoteClusterLayer(notes: notes, onTap: onTap ?? (_) {}),
        ],
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder pin(String id) => find.byKey(ValueKey<String>('note_pin_$id'));

/// Chạm rồi tua đồng hồ giả qua ngưỡng nhấn đúp của bản đồ.
///
/// FlutterMap giữ cuộc phân xử cử chỉ khoảng 300 ms sau lần chạm đầu để phân biệt chạm
/// đơn với nhấn đúp; pumpAndSettle chỉ tua ~100 ms nên không đủ. Bước tua thứ hai dọn nốt
/// các bộ đếm 250 ms của bản đồ, nếu không test sau sẽ báo "Timer is still pending".
Future<void> tapPin(WidgetTester tester, String id) async {
  await tester.tap(pin(id));
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('hai ghi chú xa nhau: hai ghim riêng, không có cụm', (tester) async {
    await pumpLayer(tester, <Note>[note('a', north), note('b', south)]);

    expect(pin('a'), findsOneWidget);
    expect(pin('b'), findsOneWidget);
    expect(find.byType(ClusterBadge), findsNothing);
  });

  testWidgets('hai ghi chú cùng vị trí: gộp thành một cụm hiện số 2', (tester) async {
    await pumpLayer(tester, <Note>[note('a', center), note('b', center)]);

    expect(find.byType(ClusterBadge), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(pin('a'), findsNothing);
    expect(pin('b'), findsNothing);
  });

  testWidgets('ba ghi chú cùng vị trí: cụm hiện số 3', (tester) async {
    await pumpLayer(tester, <Note>[
      note('a', center),
      note('b', center),
      note('c', center),
    ]);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('một ghim đơn: chạm gọi onTap với đúng ghi chú', (tester) async {
    Note? tapped;
    await pumpLayer(tester, <Note>[note('a', north)], onTap: (Note n) => tapped = n);

    await tapPin(tester, 'a');

    expect(tapped?.id, 'a');
  });

  testWidgets('danh sách rỗng: không dựng gì, không lỗi', (tester) async {
    await pumpLayer(tester, const <Note>[]);

    expect(find.byType(ClusterBadge), findsNothing);
    expect(find.byKey(const ValueKey<String>('note_pin_a')), findsNothing);
  });

  testWidgets('đổi danh sách ghi chú: lớp cập nhật theo', (tester) async {
    await pumpLayer(tester, <Note>[note('a', north), note('b', south)]);
    expect(pin('b'), findsOneWidget);

    await pumpLayer(tester, <Note>[note('a', north)]);
    expect(pin('a'), findsOneWidget);
    expect(pin('b'), findsNothing);
  });

  testWidgets('sửa ghi chú (updatedAt đổi): onTap nhận bản mới', (tester) async {
    Note? tapped;
    await pumpLayer(tester, <Note>[note('a', north)], onTap: (Note n) => tapped = n);

    final DateTime later = DateTime.utc(2026, 10, 12);
    await pumpLayer(
      tester,
      <Note>[note('a', north, updatedAt: later)],
      onTap: (Note n) => tapped = n,
    );
    await tapPin(tester, 'a');

    expect(tapped?.updatedAt, later);
  });

  group('ClusterBadge', () {
    Future<void> pumpBadge(WidgetTester t, int count) => t.pumpWidget(
        MaterialApp(home: Scaffold(body: ClusterBadge(count: count))));

    testWidgets('hiện đúng số', (tester) async {
      await pumpBadge(tester, 7);
      expect(find.text('7'), findsOneWidget);
    });

    testWidgets('từ 100 trở lên hiện 99+', (tester) async {
      await pumpBadge(tester, 150);
      expect(find.text('99+'), findsOneWidget);
    });
  });
}