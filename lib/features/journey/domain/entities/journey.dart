import 'package:equatable/equatable.dart';

import 'track_point.dart';

class Journey extends Equatable {
  const Journey({
    required this.id,
    required this.name,
    required this.startedAt,
    this.endedAt,
    this.points = const <TrackPoint>[],
    this.distanceM = 0,
    this.isSynced = false,
    this.isDeleted = false,
  });

  final String id;
  final String name;

  final DateTime startedAt;

  final DateTime? endedAt;

  final List<TrackPoint> points;

  final double distanceM;
  final bool isSynced;
  final bool isDeleted;

  bool get isActive => endedAt == null;

  Duration get duration => (endedAt ?? DateTime.now().toUtc()).difference(startedAt);

  Journey copyWith({
    String? name,
    DateTime? endedAt,
    List<TrackPoint>? points,
    double? distanceM,
    bool? isSynced,
    bool? isDeleted,
  }) {
    return Journey(
      id: id,
      name: name ?? this.name,
      startedAt: startedAt,
      endedAt: endedAt ?? this.endedAt,
      points: points ?? this.points,
      distanceM: distanceM ?? this.distanceM,
      isSynced: isSynced ?? this.isSynced,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        id, name, startedAt, endedAt, points, distanceM, isSynced, isDeleted,
      ];
}