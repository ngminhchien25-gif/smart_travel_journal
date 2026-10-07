import 'package:latlong2/latlong.dart';

import '../../notes/domain/entities/note.dart';
import '../domain/entities/journey.dart';

sealed class TimelineEntry {
  const TimelineEntry();

  DateTime get time;
  LatLng get position;
}

class TimelineStart extends TimelineEntry {
  const TimelineStart({required this.time, required this.position});

  @override
  final DateTime time;
  @override
  final LatLng position;
}

class TimelineNote extends TimelineEntry {
  const TimelineNote(this.note);

  final Note note;

  @override
  DateTime get time => note.createdAt;
  @override
  LatLng get position => note.position;
}

class TimelineEnd extends TimelineEntry {
  const TimelineEnd({required this.time, required this.position});

  @override
  final DateTime time;
  @override
  final LatLng position;
}
List<TimelineEntry> buildTimeline(Journey journey, List<Note> notes) {
  final List<Note> mine = notes
      .where((Note n) => n.journeyId == journey.id && !n.isDeleted)
      .toList()
    ..sort((Note a, Note b) => a.createdAt.compareTo(b.createdAt));

  if (journey.points.isEmpty) {
    return <TimelineEntry>[for (final Note n in mine) TimelineNote(n)];
  }

  return <TimelineEntry>[
    TimelineStart(
      time: journey.startedAt,
      position: journey.points.first.position,
    ),
    for (final Note n in mine) TimelineNote(n),
    TimelineEnd(
      time: journey.endedAt ?? journey.startedAt,
      position: journey.points.last.position,
    ),
  ];
}