import 'package:hive/hive.dart';

import '../journey_boxes.dart';
import 'journey_model.dart';
import 'track_point_model.dart';
class TrackPointModelAdapter extends TypeAdapter<TrackPointModel> {
  @override
  int get typeId => JourneyBoxes.trackPointTypeId;

  @override
  TrackPointModel read(BinaryReader reader) {
    final int count = reader.readByte();
    final Map<int, dynamic> f = <int, dynamic>{
      for (int i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return TrackPointModel(
      latitude: f[0] as double,
      longitude: f[1] as double,
      accuracyM: f[2] as double,
      timestampMs: f[3] as int,
    );
  }

  @override
  void write(BinaryWriter writer, TrackPointModel obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)..write(obj.latitude)
      ..writeByte(1)..write(obj.longitude)
      ..writeByte(2)..write(obj.accuracyM)
      ..writeByte(3)..write(obj.timestampMs);
  }

  @override
  bool operator ==(Object other) =>
      other is TrackPointModelAdapter && typeId == other.typeId;

  @override
  int get hashCode => typeId.hashCode;
}

class JourneyModelAdapter extends TypeAdapter<JourneyModel> {
  @override
  int get typeId => JourneyBoxes.journeyTypeId;

  @override
  JourneyModel read(BinaryReader reader) {
    final int count = reader.readByte();
    final Map<int, dynamic> f = <int, dynamic>{
      for (int i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return JourneyModel(
      id: f[0] as String,
      name: f[1] as String,
      startedAtMs: f[2] as int,
      endedAtMs: f[3] as int?,
      points: (f[4] as List<dynamic>?)?.cast<TrackPointModel>() ??
          const <TrackPointModel>[],
      distanceM: (f[5] as double?) ?? 0,
      isSynced: f[6] as bool? ?? false,
      isDeleted: f[7] as bool? ?? false,
    );
  }

  @override
  void write(BinaryWriter writer, JourneyModel obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)..write(obj.id)
      ..writeByte(1)..write(obj.name)
      ..writeByte(2)..write(obj.startedAtMs)
      ..writeByte(3)..write(obj.endedAtMs)
      ..writeByte(4)..write(obj.points)
      ..writeByte(5)..write(obj.distanceM)
      ..writeByte(6)..write(obj.isSynced)
      ..writeByte(7)..write(obj.isDeleted);
  }

  @override
  bool operator ==(Object other) =>
      other is JourneyModelAdapter && typeId == other.typeId;

  @override
  int get hashCode => typeId.hashCode;
}