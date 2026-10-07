import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';
import 'package:smart_travel_journal/features/journey/presentation/timeline.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';

final DateTime _t0 = DateTime.utc(2026, 10, 5, 8);

TrackPoint tp(double lat, double lng, {int min = 0}) => TrackPoint(
      position: LatLng(lat, lng),
      accuracyM: 5,
      timestamp: _t0.add(Duration(minutes: min)),
    );

Journey journey({List<TrackPoint>? points}) => Journey(
      id: 'j1',
      name: 'Đi chơi',
      startedAt: _t0,
      endedAt: _t0.add(const Duration(hours: 1)),
      points: points ?? <TrackPoint>[tp(1, 1), tp(2, 2, min: 60)],
    );

Note note(
  String id, {
  String? journeyId = 'j1',
  int min = 10,
  bool deleted = false,
}) =>
    Note(
      id: id,
      title: 'N$id',
      category: NoteCategory.cafe,
      position: LatLng(1.5, 1.5),
      journeyId: journeyId,
      createdAt: _t0.add(Duration(minutes: min)),
      updatedAt: _t0.add(Duration(minutes: min)),
      isDeleted: deleted,
    );

void main() {
  test('chỉ điểm đầu và cuối khi không có ghi chú', () {
    final List<TimelineEntry> e = buildTimeline(journey(), const <Note>[]);
    expect(e, hasLength(2));
    expect(e.first, isA<TimelineStart>());
    expect(e.last, isA<TimelineEnd>());
  });

  test('điểm đầu/cuối lấy vị trí từ điểm đầu/cuối của đường', () {
    final List<TimelineEntry> e = buildTimeline(journey(), const <Note>[]);
    expect(e.first.position, const LatLng(1, 1));
    expect(e.last.position, const LatLng(2, 2));
    expect(e.first.time, _t0);
    expect(e.last.time, _t0.add(const Duration(hours: 1)));
  });

  test('ghi chú nằm giữa và sắp theo thời điểm tạo', () {
    final List<TimelineEntry> e = buildTimeline(journey(), <Note>[
      note('late', min: 40),
      note('early', min: 5),
    ]);
    expect(e.map((TimelineEntry x) => x.runtimeType).toList(),
        <Type>[TimelineStart, TimelineNote, TimelineNote, TimelineEnd]);
    expect((e[1] as TimelineNote).note.id, 'early');
    expect((e[2] as TimelineNote).note.id, 'late');
  });

  test('bỏ ghi chú của hành trình khác, ghi chú không gắn hành trình và đã xóa', () {
    final List<TimelineEntry> e = buildTimeline(journey(), <Note>[
      note('mine'),
      note('other', journeyId: 'j2'),
      note('none', journeyId: null),
      note('gone', deleted: true),
    ]);
    final List<String> ids =
        e.whereType<TimelineNote>().map((TimelineNote n) => n.note.id).toList();
    expect(ids, <String>['mine']);
  });

  test('ghi chú lệch thời gian vẫn không vượt ra ngoài điểm đầu/cuối', () {
    final List<TimelineEntry> e =
        buildTimeline(journey(), <Note>[note('before', min: -30)]);
    expect(e.first, isA<TimelineStart>());
    expect(e.last, isA<TimelineEnd>());
    expect(e[1], isA<TimelineNote>());
  });

  test('không có điểm đường đi: chỉ trả các ghi chú', () {
    final List<TimelineEntry> e = buildTimeline(
      journey(points: const <TrackPoint>[]),
      <Note>[note('a')],
    );
    expect(e, hasLength(1));
    expect(e.single, isA<TimelineNote>());
  });
}