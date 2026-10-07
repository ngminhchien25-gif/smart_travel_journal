import 'package:equatable/equatable.dart';

import '../../../notes/domain/entities/note.dart';
class PlaceCandidate extends Equatable {
  const PlaceCandidate({
    required this.note,
    required this.distanceM,
    this.ratingSum = 0,
    this.ratingCount = 0,
  });

  final Note note;

  final double distanceM;
  final int ratingSum;
  final int ratingCount;

  @override
  List<Object?> get props => <Object?>[note, distanceM, ratingSum, ratingCount];
}