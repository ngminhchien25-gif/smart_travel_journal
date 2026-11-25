import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import '../../../notes/domain/entities/note.dart';
import '../../../notes/domain/entities/note_category.dart';

/// Phần của một ghi chú mà việc xếp hạng địa điểm cần: nhóm, vị trí, điểm đã chấm, đã xóa chưa.
class NoteSignal extends Equatable {
  const NoteSignal({
    required this.category,
    required this.position,
    this.rating,
    this.isDeleted = false,
  });

  factory NoteSignal.fromNote(Note n) => NoteSignal(
        category: n.category,
        position: n.position,
        rating: n.rating,
        isDeleted: n.isDeleted,
      );

  final NoteCategory category;
  final LatLng position;
  final int? rating;
  final bool isDeleted;

  @override
  List<Object?> get props => <Object?>[category, position, rating, isDeleted];
}
