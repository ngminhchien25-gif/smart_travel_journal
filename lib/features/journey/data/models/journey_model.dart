import '../../domain/entities/journey.dart';
import 'track_point_model.dart';

class JourneyModel {
  const JourneyModel({
    required this.id,
    required this.name,
    required this.startedAtMs,
    this.endedAtMs,
    this.points = const <TrackPointModel>[],
    this.distanceM = 0,
    this.isSynced = false,
    this.isDeleted = false,
  });

  final String id;
  final String name;
  final int startedAtMs;

  final int? endedAtMs;

  final List<TrackPointModel> points;
  final double distanceM;
  final bool isSynced;
  final bool isDeleted;

  factory JourneyModel.fromEntity(Journey j) => JourneyModel(
        id: j.id,
        name: j.name,
        startedAtMs: j.startedAt.millisecondsSinceEpoch,
        endedAtMs: j.endedAt?.millisecondsSinceEpoch,
        points: j.points.map(TrackPointModel.fromEntity).toList(),
        distanceM: j.distanceM,
        isSynced: j.isSynced,
        isDeleted: j.isDeleted,
      );

  Journey toEntity() => Journey(
        id: id,
        name: name,
        startedAt: DateTime.fromMillisecondsSinceEpoch(startedAtMs, isUtc: true),
        endedAt: endedAtMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(endedAtMs!, isUtc: true),
        points: points.map((TrackPointModel p) => p.toEntity()).toList(),
        distanceM: distanceM,
        isSynced: isSynced,
        isDeleted: isDeleted,
      );
}