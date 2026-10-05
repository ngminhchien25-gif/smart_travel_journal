import 'package:hive/hive.dart';

import '../notes_boxes.dart';
import 'note_model.dart';
class NoteModelAdapter extends TypeAdapter<NoteModel> {
  @override
  int get typeId => NotesBoxes.noteTypeId;

  @override
  NoteModel read(BinaryReader reader) {
    final int count = reader.readByte();
    final Map<int, dynamic> f = <int, dynamic>{
      for (int i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return NoteModel(
      id: f[0] as String,
      title: f[1] as String,
      content: f[2] as String?,
      categoryId: f[3] as String,
      rating: f[4] as int?,
      isPublic: f[5] as bool? ?? false,
      latitude: f[6] as double,
      longitude: f[7] as double,
      imagePaths: (f[8] as List<dynamic>?)?.cast<String>() ?? const <String>[],
      journeyId: f[9] as String?,
      createdAtMs: f[10] as int,
      updatedAtMs: f[11] as int,
      isSynced: f[12] as bool? ?? false,
      isDeleted: f[13] as bool? ?? false,
    );
  }

  @override
  void write(BinaryWriter writer, NoteModel obj) {
    writer
      ..writeByte(14)
      ..writeByte(0)..write(obj.id)
      ..writeByte(1)..write(obj.title)
      ..writeByte(2)..write(obj.content)
      ..writeByte(3)..write(obj.categoryId)
      ..writeByte(4)..write(obj.rating)
      ..writeByte(5)..write(obj.isPublic)
      ..writeByte(6)..write(obj.latitude)
      ..writeByte(7)..write(obj.longitude)
      ..writeByte(8)..write(obj.imagePaths)
      ..writeByte(9)..write(obj.journeyId)
      ..writeByte(10)..write(obj.createdAtMs)
      ..writeByte(11)..write(obj.updatedAtMs)
      ..writeByte(12)..write(obj.isSynced)
      ..writeByte(13)..write(obj.isDeleted);
  }

  @override
  bool operator ==(Object other) =>
      other is NoteModelAdapter && typeId == other.typeId;

  @override
  int get hashCode => typeId.hashCode;
}