import 'package:flutter/material.dart';

import '../domain/entities/note_category.dart';

extension NoteCategoryStyle on NoteCategory {
  IconData get icon => switch (this) {
        NoteCategory.food => Icons.restaurant,
        NoteCategory.cafe => Icons.local_cafe,
        NoteCategory.sightseeing => Icons.photo_camera,
        NoteCategory.lodging => Icons.hotel,
        NoteCategory.shopping => Icons.shopping_bag,
        NoteCategory.warning => Icons.warning_amber_rounded,
        NoteCategory.other => Icons.place,
      };

  Color get color => switch (this) {
        NoteCategory.food => const Color(0xFFE64A19),
        NoteCategory.cafe => const Color(0xFF6D4C41),
        NoteCategory.sightseeing => const Color(0xFF1E88E5),
        NoteCategory.lodging => const Color(0xFF8E24AA),
        NoteCategory.shopping => const Color(0xFFD81B60),
        NoteCategory.warning => const Color(0xFFF9A825),
        NoteCategory.other => const Color(0xFF546E7A),
      };
}