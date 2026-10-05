import 'package:hive/hive.dart';
import '../notes_boxes.dart';
import 'sync_operation_model.dart';

class SyncOperationModelAdapter extends TypeAdapter<SyncOperationModel> {
  @override
  int get typeId => NotesBoxes.syncOperationTypeId;

  @override
  SyncOperationModel read(BinaryReader reader) {
    final int count = reader.readByte();
    final Map<int, dynamic> f = <int, dynamic>{
      for (int i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return SyncOperationModel(
      noteId: f[0] as String,
      // Lưu tên enum, không lưu index.
      type: SyncOperationType.values.firstWhere(
        (SyncOperationType t) => t.name == f[1],
        orElse: () => SyncOperationType.update,
      ),
      createdAtMs: f[2] as int,
      retryCount: f[3] as int? ?? 0,
    );
  }

  @override
  void write(BinaryWriter writer, SyncOperationModel obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)..write(obj.noteId)
      ..writeByte(1)..write(obj.type.name)
      ..writeByte(2)..write(obj.createdAtMs)
      ..writeByte(3)..write(obj.retryCount);
  }

  @override
  bool operator ==(Object other) =>
      other is SyncOperationModelAdapter && typeId == other.typeId;

  @override
  int get hashCode => typeId.hashCode;
}