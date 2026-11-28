// test/tool/bench_place_search_test.dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/places/data/datasources/place_local_data_source.dart';
import 'package:smart_travel_journal/features/places/data/models/place_model.dart';
import 'package:smart_travel_journal/features/places/data/place_search_service.dart';

class _FakeLocal implements PlaceLocalDataSource {
  final Map<String, PlaceModel> places = <String, PlaceModel>{};

  @override
  Future<void> upsertAll(List<PlaceModel> p) async {
    for (final PlaceModel x in p) {
      places[x.id] = x;
    }
  }

  @override
  List<PlaceModel> all() => places.values.toList();

  @override
  int? areaFetchedAtMs(String key) => null;

  @override
  Future<void> markAreaFetched(String key, int atMs) async {}
}

/// Phân bố nhóm đúng như Bảng 3.x của báo cáo (tổng 9.495).
const Map<String, int> _categoryCounts = <String, int>{
  'tham_quan': 68,
  'luu_tru': 797,
  'mua_sam': 1456,
  'an_uong': 2300,
  'ca_phe': 1275,
  'khac': 3599,
};

const Map<String, List<String>> _prefixes = <String, List<String>>{
  'tham_quan': <String>['Công viên', 'Chùa', 'Bảo tàng', 'Di tích'],
  'luu_tru': <String>['Khách sạn', 'Nhà nghỉ', 'Homestay', 'Hotel'],
  'mua_sam': <String>['Siêu thị', 'Cửa hàng', 'Chợ', 'Tiệm'],
  'an_uong': <String>['Quán ăn', 'Phở', 'Bún bò', 'Cơm tấm', 'Nhà hàng'],
  'ca_phe': <String>['Cà phê', 'Quán cà phê', 'Trà sữa'],
  'khac': <String>['Nhà thờ', 'Trường', 'Bệnh viện', 'Ngân hàng'],
};

const List<String> _names = <String>[
  'Đức Bà',
  'Bến Thành',
  'Bình Tây',
  'Phụng Sơn',
  'Sân Vườn',
  'Mười',
  'Hoa Sen',
  'Thảo Điền',
  'Tân Định',
  'Phú Nhuận',
  'Gò Vấp',
  'Bách Khoa',
  'Kinh Tế',
  'Thống Nhất',
  'Hòa Bình',
  'Ánh Dương',
  'Minh Khai',
  'Lê Lợi',
  'Nguyễn Huệ',
  'Trần Hưng Đạo',
  'Võ Thị Sáu',
  'Cô Ba',
  'Bà Năm',
  'Út Hiền',
  'Sài Gòn',
];

List<PlaceModel> _buildPlaces() {
  final Random rnd = Random(42); // hạt cố định để lần đo lặp lại được
  final List<PlaceModel> out = <PlaceModel>[];
  int n = 0;
  _categoryCounts.forEach((String cat, int count) {
    final List<String> pre = _prefixes[cat]!;
    for (int i = 0; i < count; i++) {
      final String name =
          '${pre[rnd.nextInt(pre.length)]} ${_names[rnd.nextInt(_names.length)]} ${rnd.nextInt(500)}';
      out.add(
        PlaceModel(
          id: 'node/${n++}',
          name: name,
          categoryId: cat,
          // Rải trong vùng 12 km quanh tâm đo (10,8535; 106,6400).
          latitude: 10.8535 + (rnd.nextDouble() - 0.5) * 0.2,
          longitude: 106.6400 + (rnd.nextDouble() - 0.5) * 0.2,
          fetchedAtMs: 0,
        ),
      );
    }
  });
  // Nơi có thật dùng cho câu tìm "duc ba".
  out.add(
    PlaceModel(
      id: 'way/2',
      name: 'Nhà thờ Đức Bà',
      categoryId: 'khac',
      latitude: 10.7798,
      longitude: 106.6990,
      fetchedAtMs: 0,
    ),
  );
  return out;
}

double _pct(List<int> sortedUs, double p) =>
    sortedUs[((sortedUs.length - 1) * p).round()] / 1000.0;

void main() {
  test('đo thời gian tìm theo tên trên ~9.495 địa điểm', () {
    final _FakeLocal local = _FakeLocal();
    for (final PlaceModel m in _buildPlaces()) {
      local.places[m.id] = m;
    }
    final PlaceSearchService service = PlaceSearchService(local);
    const LatLng here = LatLng(10.7725, 106.6980); // Chợ Bến Thành

    final Stopwatch build = Stopwatch()..start();
    final int size = service.size; // dựng chỉ mục lần đầu
    build.stop();

    const List<String> queries = <String>[
      'duc ba',
      'ĐỨC BÀ',
      'ba',
      'nha tho',
      'quan ca phe',
      'khach san',
      'zzzz',
    ];
    const int warmup = 20, runs = 200;
    final StringBuffer report = StringBuffer()
      ..writeln(
        'Chỉ mục: $size địa điểm, dựng lần đầu '
        '${(build.elapsedMicroseconds / 1000).toStringAsFixed(1)} ms',
      )
      ..writeln('Câu tìm | trung bình | p50 | p95 | max (ms) | số kết quả');

    final List<int> all = <int>[];
    for (final String q in queries) {
      for (int i = 0; i < warmup; i++) {
        service.search(q, near: here);
      }
      final List<int> us = <int>[];
      int hits = 0;
      for (int i = 0; i < runs; i++) {
        final Stopwatch sw = Stopwatch()..start();
        hits = service.search(q, near: here).length;
        sw.stop();
        us.add(sw.elapsedMicroseconds);
      }
      all.addAll(us);
      us.sort();
      final double mean =
          us.reduce((int a, int b) => a + b) / us.length / 1000.0;
      report.writeln(
        '"$q" | ${mean.toStringAsFixed(2)} | ${_pct(us, .5).toStringAsFixed(2)} '
        '| ${_pct(us, .95).toStringAsFixed(2)} | ${(us.last / 1000).toStringAsFixed(2)} | $hits',
      );
    }
    all.sort();
    report.writeln(
      'TỔNG: trung bình '
      '${(all.reduce((int a, int b) => a + b) / all.length / 1000).toStringAsFixed(2)} ms, '
      'p95 ${_pct(all, .95).toStringAsFixed(2)} ms',
    );
    // ignore: avoid_print
    print(report);

    expect(size, greaterThan(9000));
  });
}
