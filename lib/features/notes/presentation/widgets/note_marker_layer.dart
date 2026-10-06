import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../domain/entities/note.dart';
import '../note_category_style.dart';

class NoteMarkerLayer extends StatelessWidget {
  const NoteMarkerLayer({super.key, required this.notes, required this.onTap});

  final List<Note> notes;
  final void Function(Note note) onTap;

  @override
  Widget build(BuildContext context) {
    return MarkerLayer(
      markers: <Marker>[
        for (final Note n in notes)
          Marker(
            key: ValueKey<String>(n.id),
            point: n.position,
            width: 44,
            height: 44,
            alignment: Alignment.topCenter,
            child: GestureDetector(
              key: ValueKey<String>('note_pin_${n.id}'),
              onTap: () => onTap(n),
              child: _Pin(note: n),
            ),
          ),
      ],
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topCenter,
      children: <Widget>[
        Icon(Icons.location_on, size: 44, color: note.category.color),
        Positioned(
          top: 8,
          child: Icon(note.category.icon, size: 16, color: Colors.white),
        ),
      ],
    );
  }
}