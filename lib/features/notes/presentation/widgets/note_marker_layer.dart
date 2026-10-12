import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../domain/entities/note.dart';
import '../note_category_style.dart';

const double notePinSize = 44;

List<Marker> buildNoteMarkers(
  List<Note> notes,
  void Function(Note note) onTap,
) {
  return <Marker>[
    for (final Note n in notes)
      Marker(
        key: ValueKey<String>('note_marker_${n.id}'),
        point: n.position,
        width: notePinSize,
        height: notePinSize,
        alignment: Alignment.topCenter,
        child: GestureDetector(
          key: ValueKey<String>('note_pin_${n.id}'),
          onTap: () => onTap(n),
          child: NotePin(note: n),
        ),
      ),
  ];
}

class NoteMarkerLayer extends StatelessWidget {
  const NoteMarkerLayer({super.key, required this.notes, required this.onTap});

  final List<Note> notes;
  final void Function(Note note) onTap;

  @override
  Widget build(BuildContext context) =>
      MarkerLayer(markers: buildNoteMarkers(notes, onTap));
}

class NotePin extends StatelessWidget {
  const NotePin({super.key, required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topCenter,
      children: <Widget>[
        Icon(Icons.location_on, size: notePinSize, color: note.category.color),
        Positioned(
          top: 8,
          child: Icon(note.category.icon, size: 16, color: Colors.white),
        ),
      ],
    );
  }
}