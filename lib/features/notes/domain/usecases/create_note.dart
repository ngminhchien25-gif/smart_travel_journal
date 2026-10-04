import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/note.dart';
import '../entities/note_category.dart';
import '../note_validator.dart';
import '../repositories/note_repository.dart';

class CreateNoteParams extends Equatable {
  const CreateNoteParams({
    required this.title,
    required this.category,
    required this.position,
    this.content,
    this.rating,
    this.isPublic = false,
    this.imagePaths = const <String>[],
    this.journeyId,
  });

  final String title;
  final String? content;
  final NoteCategory category;
  final int? rating;
  final bool isPublic;
  final LatLng position;
  final List<String> imagePaths;
  final String? journeyId;

  @override
  List<Object?> get props => <Object?>[
        title, content, category, rating, isPublic, position, imagePaths, journeyId,
      ];
}

class CreateNote implements UseCase<Note, CreateNoteParams> {
  CreateNote(
    this._repository, {
    DateTime Function()? clock,
    String Function()? idGenerator,
  })  : _clock = clock ?? DateTime.now,
        _newId = idGenerator ?? (() => const Uuid().v4());

  final NoteRepository _repository;
  final DateTime Function() _clock;
  final String Function() _newId;

  @override
  Future<Either<Failure, Note>> call(CreateNoteParams p) async {
    final Failure? invalid = NoteValidator.validate(
      title: p.title,
      rating: p.rating,
      imagePaths: p.imagePaths,
    );
    if (invalid != null) return Left<Failure, Note>(invalid);

    final DateTime now = _clock().toUtc();
    final String? content = p.content?.trim();
    return _repository.createNote(Note(
      id: _newId(),
      title: p.title.trim(),
      content: (content == null || content.isEmpty) ? null : content,
      category: p.category,
      rating: p.rating,
      isPublic: p.isPublic,
      position: p.position,
      imagePaths: p.imagePaths,
      journeyId: p.journeyId,
      createdAt: now,
      updatedAt: now,
    ));
  }
}