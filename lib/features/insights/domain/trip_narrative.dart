import 'dart:convert';
import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';

import '../../../core/error/failures.dart';
import 'stay_namer.dart';
import 'trip_analysis.dart';
import 'trip_correction.dart';

enum NarrativeSource { ai, template }

class TripNarrative extends Equatable {
  const TripNarrative({
    required this.title,
    required this.summary,
    required this.source,
  });

  final String title;
  final String summary;
  final NarrativeSource source;

  @override
  List<Object?> get props => <Object?>[title, summary, source];
}

class DiarySegmentData extends Equatable {
  const DiarySegmentData({
    required this.kind,
    required this.start,
    required this.minutes,
    this.mode,
    this.distanceM,
    this.place,
    this.placeFromNote,
  });

  final String kind; 
  final String start; 
  final int minutes;
  final String? mode;
  final int? distanceM;
  final String? place;
  final bool? placeFromNote;

  Map<String, Object?> toJson() => <String, Object?>{
        'kind': kind,
        'start': start,
        'minutes': minutes,
        if (mode != null) 'mode': mode,
        if (distanceM != null) 'distance_m': distanceM,
        if (place != null) 'place': place,
        if (place != null && placeFromNote != null)
          'place_source': placeFromNote! ? 'note' : 'osm',
      };

  @override
  List<Object?> get props =>
      <Object?>[kind, start, minutes, mode, distanceM, place, placeFromNote];
}

class DiaryRequest extends Equatable {
  const DiaryRequest({required this.date, required this.segments});

  final String date; 
  final List<DiarySegmentData> segments;

  Map<String, Object?> toJson() => <String, Object?>{
        'date': date,
        'segments': <Map<String, Object?>>[
          for (final DiarySegmentData s in segments) s.toJson(),
        ],
      };

  String get fingerprint => jsonEncode(toJson());

  @override
  List<Object?> get props => <Object?>[date, segments];
}

abstract class TripNarrator {
  Future<Either<Failure, TripNarrative>> narrate(DiaryRequest request);
}

class StoredNarrative extends Equatable {
  const StoredNarrative(this.fingerprint, this.narrative);

  final String fingerprint;
  final TripNarrative narrative;

  @override
  List<Object?> get props => <Object?>[fingerprint, narrative];
}

abstract class TripNarrativeStore {
  StoredNarrative? read(String journeyId);

  Future<void> save(String journeyId, StoredNarrative narrative);
}

const int kMaxDiarySegments = 40;
const int _maxPlaceChars = 80;

String _two(int v) => v.toString().padLeft(2, '0');

DateTime _local(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();

DiaryRequest? buildDiaryRequest({
  required List<TripSegment> segments,
  required Map<int, NamedPlace> places,
  List<TripCorrection> corrections = const <TripCorrection>[],
}) {
  final List<DiarySegmentData> out = <DiarySegmentData>[];
  DateTime? first;
  for (final TripSegment s in segments) {
    if (out.length >= kMaxDiarySegments) break;
    final DateTime start = _local(s.startMs);
    final String hhmm = '${_two(start.hour)}:${_two(start.minute)}';
    final int minutes = math.max(1, (s.duration.inSeconds / 60).round());
    switch (s) {
      case TripLeg():
        out.add(DiarySegmentData(
          kind: 'leg',
          start: hhmm,
          minutes: minutes,
          mode: effectiveMode(s, corrections),
          distanceM: s.distanceM.round(),
        ));
      case TripStay():
        final NamedPlace? p = places[s.startMs];
        String? name = p?.name.trim();
        if (name != null && name.isEmpty) name = null;
        if (name != null && name.length > _maxPlaceChars) {
          name = name.substring(0, _maxPlaceChars);
        }
        out.add(DiarySegmentData(
          kind: 'stay',
          start: hhmm,
          minutes: minutes,
          place: name,
          placeFromNote: name == null ? null : p?.fromNote,
        ));
      case TripGap():
        continue;
    }
    first ??= start;
  }
  if (out.isEmpty || first == null) return null;
  return DiaryRequest(
    date: '${first.year}-${_two(first.month)}-${_two(first.day)}',
    segments: out,
  );
}

String _minutesText(int m) {
  if (m < 60) return '$m phút';
  final int h = m ~/ 60;
  final int r = m % 60;
  return r == 0 ? '$h giờ' : '$h giờ ${_two(r)} phút';
}

String _distanceText(int meters) => meters < 1000
    ? '$meters m'
    : '${(meters / 1000).toStringAsFixed(2).replaceAll('.', ',')} km';

String _verb(String? mode) => switch (mode) {
      'walk' => 'đi bộ',
      'bike' => 'đạp xe',
      'bus' => 'đi xe buýt',
      'motorbike' => 'đi xe máy',
      'car' => 'đi ô tô',
      'motor' => 'đi xe cơ giới',
      _ => 'di chuyển',
    };

TripNarrative templateNarrative(DiaryRequest r) {
  final List<String> phrases = <String>[
    for (final DiarySegmentData s in r.segments)
      if (s.kind == 'stay')
        'dừng ${_minutesText(s.minutes)}${s.place != null ? ' tại ${s.place}' : ''}'
      else
        '${_verb(s.mode)} ${_minutesText(s.minutes)}'
            '${s.distanceM != null ? ' (${_distanceText(s.distanceM!)})' : ''}',
  ];
  final String body = phrases.length == 1
      ? phrases.first
      : '${phrases.take(phrases.length - 1).join(', ')}, rồi ${phrases.last}';
  final List<String> d = r.date.split('-');
  return TripNarrative(
    title: 'Hành trình ngày ${d[2]}/${d[1]}',
    summary: '${body[0].toUpperCase()}${body.substring(1)}.',
    source: NarrativeSource.template,
  );
}