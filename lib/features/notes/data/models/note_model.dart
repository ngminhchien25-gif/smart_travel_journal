import 'package:latlong2/latlong.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/note_category.dart';

class NoteModel {
  const NoteModel({
    required this.id,
    required this.title,
    required this.categoryId,
    required this.latitude,
    required this.longitude,
    required this.createdAtMs,
    required this.updatedAtMs,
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

  final String categoryId;
  final int? rating;
  final bool isPublic;
  final double latitude;
  final double longitude;
  final List<String> imagePaths;
  final String? journeyId;

  /// Epoch millisecond UTC.
  final int createdAtMs;
  final int updatedAtMs;
  final bool isSynced;
  final bool isDeleted;

  factory NoteModel.fromEntity(Note n) => NoteModel(
        id: n.id,
        title: n.title,
        content: n.content,
        categoryId: n.category.id,
        rating: n.rating,
        isPublic: n.isPublic,
        latitude: n.position.latitude,
        longitude: n.position.longitude,
        imagePaths: List<String>.of(n.imagePaths),
        journeyId: n.journeyId,
        createdAtMs: n.createdAt.millisecondsSinceEpoch,
        updatedAtMs: n.updatedAt.millisecondsSinceEpoch,
        isSynced: n.isSynced,
        isDeleted: n.isDeleted,
      );

  Note toEntity() => Note(
        id: id,
        title: title,
        content: content,
        category: NoteCategory.fromId(categoryId),
        rating: rating,
        isPublic: isPublic,
        position: LatLng(latitude, longitude),
        imagePaths: List<String>.of(imagePaths),
        journeyId: journeyId,
        createdAt: DateTime.fromMillisecondsSinceEpoch(createdAtMs, isUtc: true),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedAtMs, isUtc: true),
        isSynced: isSynced,
        isDeleted: isDeleted,
      );
}