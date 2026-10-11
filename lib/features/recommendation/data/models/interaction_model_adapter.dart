import 'package:hive/hive.dart';

import '../recommendation_boxes.dart';
import 'interaction_model.dart';

class InteractionModelAdapter extends TypeAdapter<InteractionModel> {
  @override
  int get typeId => RecommendationBoxes.interactionTypeId;

  @override
  InteractionModel read(BinaryReader reader) {
    final int count = reader.readByte();
    final Map<int, dynamic> f = <int, dynamic>{
      for (int i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return InteractionModel(
      noteId: f[0] as String,
      type: InteractionType.values.firstWhere(
        (InteractionType t) => t.name == f[1],
        orElse: () => InteractionType.dismissed,
      ),
      atMs: f[2] as int,
    );
  }

  @override
  void write(BinaryWriter writer, InteractionModel obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)..write(obj.noteId)
      ..writeByte(1)..write(obj.type.name)
      ..writeByte(2)..write(obj.atMs);
  }

  @override
  bool operator ==(Object other) =>
      other is InteractionModelAdapter && typeId == other.typeId;

  @override
  int get hashCode => typeId.hashCode;
}