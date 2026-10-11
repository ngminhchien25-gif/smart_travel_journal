import 'package:hive/hive.dart';

import '../models/interaction_model.dart';

abstract class InteractionLocalDataSource {
  Future<void> record(InteractionModel interaction);

  Set<String> noteIdsSince(InteractionType type, int sinceMs);
}

class InteractionLocalDataSourceImpl implements InteractionLocalDataSource {
  InteractionLocalDataSourceImpl(this._box);

  final Box<InteractionModel> _box;

  @override
  Future<void> record(InteractionModel interaction) =>
      _box.put(interaction.key, interaction);

  @override
  Set<String> noteIdsSince(InteractionType type, int sinceMs) {
    return <String>{
      for (final InteractionModel m in _box.values)
        if (m.type == type && m.atMs >= sinceMs) m.noteId,
    };
  }
}