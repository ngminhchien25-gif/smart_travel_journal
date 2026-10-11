enum InteractionType { dismissed }

class InteractionModel {
  const InteractionModel({
    required this.noteId,
    required this.type,
    required this.atMs,
  });

  final String noteId;
  final InteractionType type;

  final int atMs;

  String get key => '${type.name}:$noteId';
}