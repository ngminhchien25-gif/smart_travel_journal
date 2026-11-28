// test/tool/eval_personalization_test.dart
// Chạy: flutter test test/tool/eval_personalization_test.dart
//
// Phép đo offline "giấu một nơi đã ghé, xem hệ thống có xếp nó lên đầu không" trên chuyến thật.
// Dữ liệu: ml/data/diago_trips.json (xuất từ ứng dụng) + assets/places/places_seed.json (địa điểm nhúng sẵn).
// Điểm dừng (>= 10 phút) được suy ra bằng đúng bộ phân tích đã triển khai, rồi gắn với địa điểm gần nhất trong
// 60 m (cùng bán kính với StayNamer). Kết quả in ra bảng và ghi vào ml/out/personalization_eval.json.
//
// Giới hạn (phải nêu trong báo cáo): chỉ một người dùng, ít chuyến; ghi chú không có trong tệp xuất nên (ii) và (iii)
// dùng ghi chú giả lập từ các lượt ghé khác; kết quả sơ bộ, chưa chứng minh được hiệu quả.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/geo/geo_utils.dart';
import 'package:smart_travel_journal/features/insights/domain/mode_classifier.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/personalization/domain/ranking_evaluation.dart';
import 'package:smart_travel_journal/features/personalization/domain/visit_recorder.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';

const String tripsPath = 'ml/data/diago_trips.json';
const String seedPath = 'assets/places/places_seed.json';
const String outPath = 'ml/out/personalization_eval.json';
const double stayMatchM = 60;
const Duration minStay = Duration(minutes: 10);

Place? parsePlace(Object? raw) {
  if (raw is List && raw.length >= 5) {
    final Object? id = raw[0];
    final Object? name = raw[1];
    final Object? cat = raw[2];
    final Object? lat = raw[3];
    final Object? lon = raw[4];
    if (id is! String || name is! String || cat is! String || lat is! num || lon is! num) return null;
    return Place(
      id: id,
      name: name,
      category: NoteCategory.fromId(cat),
      position: LatLng(lat.toDouble(), lon.toDouble()),
      fetchedAt: DateTime.utc(2026, 11, 1),
    );
  }
  if (raw is! Map) return null;
  final Object? id = raw['id'];
  final Object? name = raw['name'] ?? raw['n'];
  final Object? cat = raw['category'] ?? raw['cat'] ?? raw['c'];
  final Object? lat = raw['lat'] ?? raw['latitude'];
  final Object? lon = raw['lon'] ?? raw['lng'] ?? raw['longitude'];
  if (id == null || name is! String || lat is! num || lon is! num) return null;
  return Place(
    id: '$id',
    name: name,
    category: cat is String ? NoteCategory.fromId(cat) : NoteCategory.other,
    position: LatLng(lat.toDouble(), lon.toDouble()),
    fetchedAt: DateTime.utc(2026, 11, 1),
  );
}

List<Place> loadSeed(String text) {
  final Object? json = jsonDecode(text);
  final Object? list = json is Map ? (json['places'] ?? json['items'] ?? json['data']) : json;
  if (list is! List) return const <Place>[];
  return <Place>[
    for (final Object? e in list)
      if (parsePlace(e) case final Place p) p,
  ];
}

void main() {
  final bool ready = File(tripsPath).existsSync() && File(seedPath).existsSync();

  test('đo cá nhân hóa trên chuyến thật', () {
    final String seedText = File(seedPath).readAsStringSync();
    final List<Place> places = loadSeed(seedText);
    if (places.isEmpty) {
      final String head = seedText.substring(0, seedText.length < 300 ? seedText.length : 300);
      fail('Không đọc được địa điểm từ $seedPath. Sửa parsePlace cho đúng định dạng. Đầu tệp: $head');
    }
    final Map<NoteCategory, int> byCategory = <NoteCategory, int>{};
    for (final Place p in places) {
      byCategory[p.category] = (byCategory[p.category] ?? 0) + 1;
    }
    // ignore: avoid_print
    print('Địa điểm nhúng sẵn: ${places.length} (${byCategory.entries.map((e) => '${e.key.id}=${e.value}').join(', ')})');

    final List<Place> searchable = <Place>[
      for (final Place p in places)
        if (kSearchableCategories.contains(p.category)) p,
    ];

    final Map<String, dynamic> json = jsonDecode(File(tripsPath).readAsStringSync()) as Map<String, dynamic>;
    final List<VisitSample> visits = <VisitSample>[];
    final Set<String> seenDays = <String>{};
    int trips = 0;
    int stays = 0;
    int longStays = 0;

    for (final dynamic t in json['trips'] as List<dynamic>) {
      final Map<String, dynamic> trip = t as Map<String, dynamic>;
      final List<TrackPoint> points = <TrackPoint>[
        for (final dynamic p in trip['points'] as List<dynamic>)
          TrackPoint(
            position: LatLng((p[1] as num).toDouble(), (p[2] as num).toDouble()),
            accuracyM: (p[3] as num).toDouble(),
            timestamp: DateTime.fromMillisecondsSinceEpoch(p[0] as int, isUtc: true),
          ),
      ];
      if (points.length < 2) continue;
      trips++;
      final int startMs = trip['start_ms'] as int;
      final int endMs = (trip['end_ms'] as int?) ?? points.last.timestamp.millisecondsSinceEpoch;
      final List<TripSegment> segments = analyzeTrip(
        points,
        ModeClassifier.bundled,
        startedAt: DateTime.fromMillisecondsSinceEpoch(startMs, isUtc: true),
        endedAt: DateTime.fromMillisecondsSinceEpoch(endMs, isUtc: true),
      );
      for (final TripSegment s in segments) {
        if (s is! TripStay) continue;
        stays++;
        if (s.duration < minStay) continue;
        longStays++;
        Place? best;
        double bestD = stayMatchM;
        for (final Place p in searchable) {
          final double d = haversineM(s.position, p.position);
          if (d <= bestD) {
            best = p;
            bestD = d;
          }
        }
        if (best == null) continue;
        final DateTime at = DateTime.fromMillisecondsSinceEpoch(s.startMs, isUtc: true);
        if (!seenDays.add(VisitRecorder.dayKey(best.id, at))) continue; // tối đa một lần mỗi (nơi, ngày)
        visits.add(VisitSample(placeId: best.id, category: best.category, position: s.position, at: at));
      }
    }
    visits.sort((VisitSample a, VisitSample b) => a.at.compareTo(b.at));

    final Set<String> distinct = <String>{for (final VisitSample v in visits) v.placeId};
    final StringBuffer report = StringBuffer()
      ..writeln('Số chuyến: $trips; điểm dừng: $stays (>= 10 phút: $longStays)')
      ..writeln('Lượt ghé gắn được địa điểm (một lần mỗi nơi mỗi ngày): ${visits.length}, '
          'số nơi khác nhau: ${distinct.length}');
    final List<Map<String, Object?>> results = <Map<String, Object?>>[];
    for (final EvalScope scope in EvalScope.values) {
      for (final HistoryMode mode in HistoryMode.values) {
        final RankingEvaluation e = evaluateRankings(visits: visits, places: places, scope: scope, mode: mode);
        report.writeln('\n${e.format()}');
        results.add(e.toJson());
      }
    }
    // ignore: avoid_print
    print('===== ĐO CÁ NHÂN HÓA =====\n$report');

    Directory('ml/out').createSync(recursive: true);
    File(outPath).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(<String, Object?>{
      'trips': trips,
      'stays': stays,
      'stays_min10': longStays,
      'visits': visits.length,
      'distinct_places': distinct.length,
      'results': results,
    }));
    expect(visits, isNotEmpty, reason: 'Không có lượt ghé nào gắn được địa điểm: kiểm tra định dạng seed và dữ liệu chuyến.');
  }, skip: ready ? null : 'Chưa có $tripsPath hoặc $seedPath');
}
