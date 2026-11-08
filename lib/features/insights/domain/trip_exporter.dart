import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import 'package:smart_travel_journal/features/insights/domain/fix_stats.dart';

import 'trip_correction.dart';
import '../../../core/error/failures.dart';
import '../../../core/utils/either_x.dart';
import '../../journey/domain/entities/journey.dart';
import '../../journey/domain/entities/track_point.dart';
import '../../journey/domain/usecases/get_journeys.dart';
import 'trip_archive.dart';

class ExportResult extends Equatable {
  const ExportResult({
    required this.path,
    required this.tripCount,
    required this.pointCount,
    required this.skippedCount,
  });

  final String path;
  final int tripCount;
  final int pointCount;

  final int skippedCount;

  @override
  List<Object?> get props => <Object?>[
    path,
    tripCount,
    pointCount,
    skippedCount,
  ];
}

class TripExporter {
  TripExporter({
    required GetJourneys getJourneys,
    required TripArchive archive,
    required Future<Directory> Function() directory,
    DateTime Function()? clock,
    TripCorrectionStore? corrections,
    FixStatsStore? fixStats,
  }) : _fixStats = fixStats,
       _corrections = corrections,
       _getJourneys = getJourneys,
       _archive = archive,
       _directory = directory,
       _clock = clock ?? DateTime.now;

  static const String fileName = 'diago_trips.json';

  final GetJourneys _getJourneys;
  final TripArchive _archive;
  final Future<Directory> Function() _directory;
  final DateTime Function() _clock;
  final TripCorrectionStore? _corrections;
  final FixStatsStore? _fixStats;

  Future<Either<Failure, ExportResult>> export() async {
    final result = await _getJourneys(const NoJourneyParams());
    final List<Journey>? journeys = result.rightOrNull;
    if (journeys == null)
      return Left<Failure, ExportResult>(result.leftOrNull!);

    final List<Map<String, Object?>> trips = <Map<String, Object?>>[];
    int points = 0;
    int skipped = 0;
    for (final Journey j in journeys.reversed) {
      final List<TrackPoint>? raw = _archive.readRaw(j.id);
      if (raw == null || raw.length < 2) {
        skipped++;
        continue;
      }
      points += raw.length;
      trips.add(<String, Object?>{
        'id': j.id,
        'name': j.name,
        'start_ms': j.startedAt.millisecondsSinceEpoch,
        'end_ms': j.endedAt?.millisecondsSinceEpoch,
        'points': <List<Object>>[
          for (final TrackPoint p in raw)
            <Object>[
              p.timestamp.millisecondsSinceEpoch,
              p.position.latitude,
              p.position.longitude,
              p.accuracyM,
            ],
        ],
        'labels': <List<Object>>[
          for (final ModeLabelEvent e in _archive.readLabels(j.id))
            <Object>[e.timestampMs, e.mode],
        ],
        'fix_stats': _fixStats?.read(j.id)?.toJson(),
        'corrections': <List<Object>>[
          for (final TripCorrection c
              in _corrections?.read(j.id) ?? const <TripCorrection>[])
            <Object>[c.startMs, c.endMs, c.mode],
        ],
      });
    }

    if (trips.isEmpty) {
      return const Left<Failure, ExportResult>(
        ValidationFailure(
          'Chưa có chuyến nào kèm dữ liệu thô. Hãy ghi một hành trình mới rồi xuất lại.',
        ),
      );
    }

    try {
      final Directory dir = await _directory();
      final File file = File('${dir.path}${Platform.pathSeparator}$fileName');
      await file.writeAsString(
        jsonEncode(<String, Object?>{
          'app': 'diago',
          'schema': 1,
          'exported_at_ms': _clock().toUtc().millisecondsSinceEpoch,
          'trips': trips,
        }),
      );
      return Right<Failure, ExportResult>(
        ExportResult(
          path: file.path,
          tripCount: trips.length,
          pointCount: points,
          skippedCount: skipped,
        ),
      );
    } on FileSystemException catch (e) {
      return Left<Failure, ExportResult>(
        CacheFailure('Không ghi được tệp: ${e.message}'),
      );
    }
  }
}
