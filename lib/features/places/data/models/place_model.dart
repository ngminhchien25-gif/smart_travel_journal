import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';

import '../../../notes/domain/entities/note_category.dart';
import '../../domain/entities/place.dart';
import '../places_boxes.dart';

class PlaceModel {
  const PlaceModel({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.latitude,
    required this.longitude,
    required this.fetchedAtMs,
  });

  final String id;
  final String name;
  final String categoryId;
  final double latitude;
  final double longitude;
  final int fetchedAtMs;

  factory PlaceModel.fromEntity(Place p) => PlaceModel(
        id: p.id,
        name: p.name,
        categoryId: p.category.id,
        latitude: p.position.latitude,
        longitude: p.position.longitude,
        fetchedAtMs: p.fetchedAt.millisecondsSinceEpoch,
      );

  Place toEntity() => Place(
        id: id,
        name: name,
        category: NoteCategory.fromId(categoryId),
        position: LatLng(latitude, longitude),
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(fetchedAtMs, isUtc: true),
      );
}

class PlaceModelAdapter extends TypeAdapter<PlaceModel> {
  @override
  int get typeId => PlacesBoxes.placeTypeId;

  @override
  PlaceModel read(BinaryReader reader) {
    final int count = reader.readByte();
    final Map<int, dynamic> f = <int, dynamic>{
      for (int i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return PlaceModel(
      id: f[0] as String,
      name: f[1] as String,
      categoryId: f[2] as String,
      latitude: f[3] as double,
      longitude: f[4] as double,
      fetchedAtMs: f[5] as int,
    );
  }

  @override
  void write(BinaryWriter writer, PlaceModel obj) {
    writer
      ..writeByte(6)
      ..writeByte(0)..write(obj.id)
      ..writeByte(1)..write(obj.name)
      ..writeByte(2)..write(obj.categoryId)
      ..writeByte(3)..write(obj.latitude)
      ..writeByte(4)..write(obj.longitude)
      ..writeByte(5)..write(obj.fetchedAtMs);
  }

  @override
  bool operator ==(Object other) =>
      other is PlaceModelAdapter && typeId == other.typeId;

  @override
  int get hashCode => typeId.hashCode;
}