import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster_2/flutter_map_marker_cluster.dart';

import '../../domain/entities/note.dart';
import 'note_marker_layer.dart';

class NoteClusterLayer extends StatelessWidget {
  const NoteClusterLayer({
    super.key,
    required this.notes,
    required this.onTap,
    this.maxClusterRadius = 50,
  });

  final List<Note> notes;
  final void Function(Note note) onTap;

  final int maxClusterRadius;

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) return const SizedBox.shrink();

    final Key layerKey = ValueKey<int>(Object.hashAll(<Object>[
      for (final Note n in notes) ...<Object>[n.id, n.updatedAt],
    ]));

    return MarkerClusterLayerWidget(
      key: layerKey,
      options: MarkerClusterLayerOptions(
        maxClusterRadius: maxClusterRadius,
        size: const Size(44, 44),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(50),
        maxZoom: 18,
        markers: buildNoteMarkers(notes, onTap),
        builder: (BuildContext context, List<Marker> markers) =>
            ClusterBadge(count: markers.length),
      ),
    );
  }
}

class ClusterBadge extends StatelessWidget {
  const ClusterBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x55000000), blurRadius: 4),
        ],
      ),
      child: Center(
        child: Text(
          count > 99 ? '99+' : '$count',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}