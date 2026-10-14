import '../../notes/domain/usecases/create_note.dart';
import '../domain/entities/ai_suggestion.dart';

CreateNoteParams noteParamsFromSuggestion(AiSuggestion s) => CreateNoteParams(
      title: s.place.name,
      content: 'Gợi ý bởi AI: ${s.reason}',
      category: s.place.category,
      position: s.place.position,
    );