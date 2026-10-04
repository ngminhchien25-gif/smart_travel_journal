import 'package:equatable/equatable.dart';
import 'note.dart';
class NoteDistance extends Equatable {
  const NoteDistance({required this.note, required this.distanceM});

  final Note note;
  final double distanceM;

  @override
  List<Object?> get props => <Object?>[note, distanceM];
}