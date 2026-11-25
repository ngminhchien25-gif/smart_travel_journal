import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/places/data/place_photo_prefetcher.dart';

const LatLng here = LatLng(10.78, 106.70);

/// Cách [here] khoảng 222 m (dưới ngưỡng 300 m) và 334 m (trên ngưỡng).
const LatLng near = LatLng(10.782, 106.70);
const LatLng far = LatLng(10.783, 106.70);

class Harness {
  Harness({this.ids = const <String>['a', 'b', 'c']}) {
    prefetcher = PlacePhotoPrefetcher(
      nearestPlaceIds: (LatLng c, int limit) async {
        queries.add((c, limit));
        final Completer<void>? g = gate;
        if (g != null) await g.future;
        if (failNearest) throw StateError('hỏng');
        return ids;
      },
      prefetch: (List<String> list) async {
        prefetched.add(List<String>.of(list));
        if (failPrefetch) throw StateError('hỏng');
      },
      clock: () => now,
    );
  }

  late final PlacePhotoPrefetcher prefetcher;
  final List<String> ids;
  final List<(LatLng, int)> queries = <(LatLng, int)>[];
  final List<List<String>> prefetched = <List<String>>[];
  DateTime now = DateTime.utc(2026, 11, 25, 8);
  Completer<void>? gate;
  bool failNearest = false;
  bool failPrefetch = false;
}

void main() {
  test(
    'lần đầu có vị trí: chạy, lấy tối đa 60 địa điểm gần nhất và tải trước ảnh',
    () async {
      final Harness h = Harness();

      await h.prefetcher.onLocation(here);

      expect(h.queries, <(LatLng, int)>[(here, 60)]);
      expect(h.prefetched, <List<String>>[
        <String>['a', 'b', 'c'],
      ]);
    },
  );

  test('di chuyển dưới 300 m và chưa đủ 10 phút: không chạy lại', () async {
    final Harness h = Harness();
    await h.prefetcher.onLocation(here);

    h.now = h.now.add(const Duration(minutes: 2));
    await h.prefetcher.onLocation(near);

    expect(h.queries, hasLength(1));
  });

  test('di chuyển từ 300 m trở lên: chạy lại', () async {
    final Harness h = Harness();
    await h.prefetcher.onLocation(here);

    h.now = h.now.add(const Duration(minutes: 1));
    await h.prefetcher.onLocation(far);

    expect(h.queries, hasLength(2));
    expect(h.queries.last.$1, far);
  });

  test('đứng yên: chạy lại sau 10 phút, chưa đủ thì không', () async {
    final Harness h = Harness();
    await h.prefetcher.onLocation(here);

    h.now = h.now.add(const Duration(minutes: 9, seconds: 59));
    await h.prefetcher.onLocation(here);
    expect(h.queries, hasLength(1));

    h.now = h.now.add(const Duration(seconds: 1));
    await h.prefetcher.onLocation(here);
    expect(h.queries, hasLength(2));
  });

  test('so với lần CHẠY trước, không phải lần gọi trước: nhích dần từng bước nhỏ vẫn tính cộng dồn', () async {
    final Harness h = Harness();
    await h.prefetcher.onLocation(here); // chạy
    await h.prefetcher.onLocation(
      const LatLng(10.7815, 106.70),
    ); // 167 m: bỏ qua
    await h.prefetcher.onLocation(far); // 334 m so với lần chạy: chạy

    expect(h.queries, hasLength(2));
  });

  test('không chạy chồng: lần gọi trong lúc đang chạy bị bỏ qua, xong thì chạy lại được', () async {
    final Harness h = Harness()..gate = Completer<void>();
    final Future<void> first = h.prefetcher.onLocation(here);
    await pumpEventQueue();

    await h.prefetcher.onLocation(far); // đang chạy: bỏ qua ngay
    expect(h.queries, hasLength(1));

    h.gate!.complete();
    await first;
    h.gate = null;
    await h.prefetcher.onLocation(far);

    expect(h.queries, hasLength(2));
  });

  test('nuốt mọi lỗi và không bị kẹt ở trạng thái "đang chạy"', () async {
    final Harness h = Harness()..failNearest = true;
    await expectLater(h.prefetcher.onLocation(here), completes);

    h.failNearest = false;
    h.failPrefetch = true;
    await expectLater(h.prefetcher.onLocation(far), completes);

    h.failPrefetch = false;
    h.now = h.now.add(const Duration(minutes: 11));
    await h.prefetcher.onLocation(far);

    expect(h.queries, hasLength(3));
    expect(h.prefetched, hasLength(2)); // lần 1 lỗi trước khi tới bước tải ảnh
  });

  test('giới hạn 60 mã dù nguồn trả nhiều hơn', () async {
    final Harness h = Harness(
      ids: <String>[for (int i = 0; i < 100; i++) 'node/$i'],
    );

    await h.prefetcher.onLocation(here);

    expect(h.prefetched.single, hasLength(60));
    expect(h.prefetched.single.first, 'node/0');
  });

  test('không có địa điểm nào quanh đây: không gọi tải trước', () async {
    final Harness h = Harness(ids: const <String>[]);

    await h.prefetcher.onLocation(here);

    expect(h.queries, hasLength(1));
    expect(h.prefetched, isEmpty);
  });
}
