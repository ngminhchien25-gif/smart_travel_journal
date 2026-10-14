import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/domain/note_validator.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/create_note.dart';
import 'package:smart_travel_journal/features/places/domain/entities/ai_suggestion.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/presentation/ai_note_params.dart';

AiSuggestion suggestion({String name = 'Cà phê muối'}) => AiSuggestion(
      place: Place(
        id: 'node/1',
        name: name,
        category: NoteCategory.cafe,
        position: const LatLng(10.7790, 106.7030),
        fetchedAt: DateTime.utc(2026, 10, 11),
      ),
      distanceM: 250,
      score: 0.9,
      reason: 'Gần bạn và hợp buổi sáng',
      generatedAt: DateTime.utc(2026, 10, 11),
    );

void main() {
  test('chuyển đúng tên, danh mục và vị trí của địa điểm', () {
    final CreateNoteParams p = noteParamsFromSuggestion(suggestion());

    expect(p.title, 'Cà phê muối');
    expect(p.category, NoteCategory.cafe);
    expect(p.position, const LatLng(10.7790, 106.7030));
  });

  test('nội dung ghi rõ nguồn là AI kèm lý do', () {
    expect(
      noteParamsFromSuggestion(suggestion()).content,
      'Gợi ý bởi AI: Gần bạn và hợp buổi sáng',
    );
  });

  test('mặc định riêng tư, không đánh giá, không ảnh, không gắn hành trình', () {
    final CreateNoteParams p = noteParamsFromSuggestion(suggestion());

    expect(p.isPublic, isFalse);
    expect(p.rating, isNull);
    expect(p.imagePaths, isEmpty);
    expect(p.journeyId, isNull);
  });

  test('tên dài đúng 120 ký tự (mức tối đa khi tải về) vẫn qua kiểm tra hợp lệ', () {
    final CreateNoteParams p = noteParamsFromSuggestion(suggestion(name: 'a' * 120));

    expect(
      NoteValidator.validate(title: p.title, rating: p.rating, imagePaths: p.imagePaths),
      isNull,
    );
  });
}