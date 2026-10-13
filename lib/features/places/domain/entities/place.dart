import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import '../../../notes/domain/entities/note_category.dart';

class Place extends Equatable {
  const Place({
    required this.id,
    required this.name,
    required this.category,
    required this.position,
    required this.fetchedAt,
  });

  final String id;
  final String name;
  final NoteCategory category;
  final LatLng position;

  /// UTC, thời điểm tải về.
  final DateTime fetchedAt;

  @override
  List<Object?> get props => <Object?>[id, name, category, position, fetchedAt];
}

class PlaceDistance extends Equatable {
  const PlaceDistance({required this.place, required this.distanceM});

  final Place place;
  final double distanceM;

  @override
  List<Object?> get props => <Object?>[place, distanceM];
}