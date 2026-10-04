import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import 'note_category.dart';

class Note extends Equatable {
  const Note({
    required this.id,
    required this.title,
    required this.category,
    required this.position,
    required this.createdAt,
    required this.updatedAt,
    this.content,
    this.rating,
    this.isPublic = false,
    this.imagePaths = const <String>[],
    this.journeyId,
    this.isSynced = false,
    this.isDeleted = false,
  });

  final String id;
  final String title;
  final String? content;
  final NoteCategory category;
  final int? rating;
  final bool isPublic;
  final LatLng position;
  final List<String> imagePaths;
  final String? journeyId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isSynced;
  final bool isDeleted;

  Note copyWith({
    String? title,
    String? content,
    bool clearContent = false,
    NoteCategory? category,
    int? rating,
    bool clearRating = false,
    bool? isPublic,
    LatLng? position,
    List<String>? imagePaths,
    String? journeyId,
    DateTime? updatedAt,
    bool? isSynced,
    bool? isDeleted,
  }) {
    return Note(
      id: id,
      title: title ?? this.title,
      content: clearContent ? null : (content ?? this.content),
      category: category ?? this.category,
      rating: clearRating ? null : (rating ?? this.rating),
      isPublic: isPublic ?? this.isPublic,
      position: position ?? this.position,
      imagePaths: imagePaths ?? this.imagePaths,
      journeyId: journeyId ?? this.journeyId,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        id, title, content, category, rating, isPublic, position,
        imagePaths, journeyId, createdAt, updatedAt, isSynced, isDeleted,
      ];
}