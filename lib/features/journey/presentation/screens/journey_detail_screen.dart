import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../insights/presentation/screens/trip_diary_screen.dart';
import '../../../../core/map/app_tile_layer.dart';
import '../../../notes/domain/entities/note.dart';
import '../../../notes/presentation/cubit/notes_cubit.dart';
import '../../../notes/presentation/cubit/notes_state.dart';
import '../../../notes/presentation/note_category_style.dart';
import '../../../notes/presentation/widgets/note_marker_layer.dart';
import '../../domain/entities/journey.dart';
import '../../domain/entities/track_point.dart';
import '../journey_format.dart';
import '../timeline.dart';

class JourneyDetailScreen extends StatefulWidget {
  const JourneyDetailScreen({super.key, required this.journey, this.tileProvider});

  final Journey journey;

  final TileProvider? tileProvider;

  @override
  State<JourneyDetailScreen> createState() => _JourneyDetailScreenState();
}

class _JourneyDetailScreenState extends State<JourneyDetailScreen> {
  static const double _itemExtent = 72;
  static const double _focusZoom = 16;

  final MapController _map = MapController();
  final ScrollController _scroll = ScrollController();
  int? _selected;

  @override
  void dispose() {
    _scroll.dispose();
    _map.dispose();
    super.dispose();
  }

  void _select(
    int index,
    List<TimelineEntry> entries, {
    required bool moveMap,
    required bool scrollList,
  }) {
    setState(() => _selected = index);
    if (moveMap) {
      _map.move(
        entries[index].position,
        math.max(_map.camera.zoom, _focusZoom),
      );
    }
    if (scrollList && _scroll.hasClients) {
      final double target = (index * _itemExtent)
          .clamp(0.0, _scroll.position.maxScrollExtent)
          .toDouble();
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Journey j = widget.journey;
    final List<LatLng> path =
        j.points.map((TrackPoint p) => p.position).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(j.name),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('open_trip_diary'),
            tooltip: 'Nhật ký tự động',
            icon: const Icon(Icons.auto_stories_outlined),
            onPressed: () =>
                openTripDiary(context, j, tileProvider: widget.tileProvider),
          ),
        ],
      ),
      body: BlocBuilder<NotesCubit, NotesState>(
        buildWhen: (NotesState p, NotesState c) => p.notes != c.notes,
        builder: (BuildContext context, NotesState notesState) {
          final List<TimelineEntry> entries =
              buildTimeline(j, notesState.notes);
          final List<Note> journeyNotes = <Note>[
            for (final TimelineEntry e in entries)
              if (e is TimelineNote) e.note,
          ];

          return Column(
            children: <Widget>[
              Expanded(
                flex: 5,
                child: _buildMap(path, journeyNotes, entries),
              ),
              _Summary(journey: j, noteCount: journeyNotes.length),
              const Divider(height: 1),
              Expanded(flex: 4, child: _buildTimeline(entries)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMap(
    List<LatLng> path,
    List<Note> notes,
    List<TimelineEntry> entries,
  ) {
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCameraFit: path.length >= 2
            ? CameraFit.bounds(
                bounds: LatLngBounds.fromPoints(path),
                padding: const EdgeInsets.all(48),
              )
            : null,
        initialCenter: path.isEmpty ? const LatLng(10.7769, 106.7009) : path.first,
        initialZoom: 15,
        minZoom: 3,
        maxZoom: 19,
      ),
      children: <Widget>[
        buildAppTileLayer(tileProvider: widget.tileProvider),
        if (path.length >= 2)
          PolylineLayer(
            polylines: <Polyline>[
              Polyline(
                points: path,
                strokeWidth: 5,
                color: const Color(0xFF1E88E5),
              ),
            ],
          ),
        if (path.isNotEmpty)
          MarkerLayer(
            markers: <Marker>[
              Marker(
                point: path.first,
                width: 24,
                height: 24,
                child: const _EndpointDot(color: Colors.green, icon: Icons.play_arrow),
              ),
              Marker(
                point: path.last,
                width: 24,
                height: 24,
                child: const _EndpointDot(color: Colors.red, icon: Icons.stop),
              ),
            ],
          ),
        NoteMarkerLayer(
          notes: notes,
          onTap: (Note n) {
            final int i = entries.indexWhere(
              (TimelineEntry e) => e is TimelineNote && e.note.id == n.id,
            );
            if (i != -1) {
              _select(i, entries, moveMap: false, scrollList: true);
            }
          },
        ),
        buildAppAttribution(),
      ],
    );
  }

  Widget _buildTimeline(List<TimelineEntry> entries) {
    return ListView.builder(
      controller: _scroll,
      itemExtent: _itemExtent,
      itemCount: entries.length,
      itemBuilder: (BuildContext context, int i) {
        final TimelineEntry e = entries[i];
        final (IconData icon, Color color, String title) = switch (e) {
          TimelineStart() => (Icons.trip_origin, Colors.green, 'Bắt đầu'),
          TimelineNote(:final Note note) =>
            (note.category.icon, note.category.color, note.title),
          TimelineEnd() => (Icons.flag, Colors.red, 'Kết thúc'),
        };
        return ListTile(
          key: ValueKey<String>('timeline_entry_$i'),
          selected: _selected == i,
          leading: Icon(icon, color: color),
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(formatTime(e.time.toLocal())),
          onTap: () =>
              _select(i, entries, moveMap: true, scrollList: false),
        );
      },
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.journey, required this.noteCount});

  final Journey journey;
  final int noteCount;

  @override
  Widget build(BuildContext context) {
    final TextStyle? style = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: <Widget>[
          Text(formatDistance(journey.distanceM), style: style),
          Text(formatDuration(journey.duration), style: style),
          Text('${journey.points.length} điểm', style: style),
          Text('$noteCount ghi chú', style: style),
        ],
      ),
    );
  }
}

class _EndpointDot extends StatelessWidget {
  const _EndpointDot({required this.color, required this.icon});

  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x55000000), blurRadius: 4),
        ],
      ),
      child: Icon(icon, size: 14, color: Colors.white),
    );
  }
}