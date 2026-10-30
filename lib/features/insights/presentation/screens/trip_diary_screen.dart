import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../domain/trip_narrative.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/map/app_tile_layer.dart';
import '../../../journey/domain/entities/journey.dart';
import '../../../journey/presentation/journey_format.dart';
import '../../domain/stay_namer.dart';
import '../../domain/trip_analysis.dart';
import '../../domain/trip_correction.dart';
import '../../domain/trip_summary.dart';
import '../cubit/trip_diary_cubit.dart';
import '../cubit/trip_diary_state.dart';
import '../trip_style.dart';

Future<void> openTripDiary(
  BuildContext context,
  Journey journey, {
  TileProvider? tileProvider,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider<TripDiaryCubit>(
        create: (_) => sl<TripDiaryCubit>()..load(journey),
        child: TripDiaryScreen(journey: journey, tileProvider: tileProvider),
      ),
    ),
  );
}

class TripDiaryScreen extends StatefulWidget {
  const TripDiaryScreen({super.key, required this.journey, this.tileProvider});

  final Journey journey;
  final TileProvider? tileProvider;

  @override
  State<TripDiaryScreen> createState() => _TripDiaryScreenState();
}

class _TripDiaryScreenState extends State<TripDiaryScreen> {
  final MapController _map = MapController();

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  DateTime _t(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();

  void _focus(TripSegment s) {
    switch (s) {
      case TripLeg(:final List<LatLng> path):
        if (path.length >= 2) {
          _map.fitCamera(CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(path),
            padding: const EdgeInsets.all(48),
          ));
        }
      case TripStay(:final LatLng position):
        _map.move(position, 17);
      case TripGap(:final LatLng from, :final LatLng to):
        _map.fitCamera(CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(<LatLng>[from, to]),
          padding: const EdgeInsets.all(48),
        ));
    }
  }

  Future<void> _pickMode(BuildContext context, TripLeg leg, String current) {
    final TripDiaryCubit cubit = context.read<TripDiaryCubit>();
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Bạn đã đi bằng gì?'),
              ),
            ),
            for (final String m in kCorrectableModes)
              ListTile(
                key: ValueKey<String>('correct_$m'),
                leading: Icon(modeIcon(m), color: modeColor(m)),
                title: Text(modeLabel(m)),
                trailing: m == current ? const Icon(Icons.check) : null,
                onTap: () {
                  Navigator.pop(ctx);
                  cubit.correct(leg, m);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nhật ký tự động')),
      body: BlocBuilder<TripDiaryCubit, TripDiaryState>(
        builder: (BuildContext context, TripDiaryState s) {
          switch (s.status) {
            case TripDiaryStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case TripDiaryStatus.unavailable:
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    s.message ?? 'Không phân tích được chuyến này.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            case TripDiaryStatus.ready:
              return _ready(context, s);
          }
        },
      ),
    );
  }

  Widget _ready(BuildContext context, TripDiaryState s) {
    final TripSummary summary =
        summarizeTrip(s.segments, corrections: s.corrections);
    return Column(
      children: <Widget>[
        Expanded(flex: 5, child: _buildMap(s)),
        _SummaryBar(summary: summary),
        const Divider(height: 1),
        Expanded(flex: 5, child: _buildList(context, s)),
      ],
    );
  }

  Widget _buildMap(TripDiaryState s) {
    final List<LatLng> all = <LatLng>[
      for (final TripSegment seg in s.segments)
        ...switch (seg) {
          TripLeg(:final List<LatLng> path) => path,
          TripStay(:final LatLng position) => <LatLng>[position],
          TripGap(:final LatLng from, :final LatLng to) => <LatLng>[from, to],
        },
    ];
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCameraFit: all.length >= 2
            ? CameraFit.bounds(
                bounds: LatLngBounds.fromPoints(all),
                padding: const EdgeInsets.all(48),
              )
            : null,
        initialCenter: all.isEmpty ? const LatLng(10.7769, 106.7009) : all.first,
        initialZoom: 15,
        minZoom: 3,
        maxZoom: 19,
      ),
      children: <Widget>[
        buildAppTileLayer(tileProvider: widget.tileProvider),
        PolylineLayer(
          polylines: <Polyline>[
            for (final TripSegment seg in s.segments)
              if (seg is TripLeg && seg.path.length >= 2)
                Polyline(
                  points: seg.path,
                  strokeWidth: 5,
                  color: modeColor(effectiveMode(seg, s.corrections)),
                ),
          ],
        ),
        MarkerLayer(
          markers: <Marker>[
            for (final TripSegment seg in s.segments)
              if (seg is TripStay)
                Marker(
                  point: seg.position,
                  width: 28,
                  height: 28,
                  child: const _StayDot(),
                ),
          ],
        ),
        buildAppAttribution(),
      ],
    );
  }

  Widget _buildList(BuildContext context, TripDiaryState s) {
    return ListView.builder(
      itemCount: s.segments.length + 1,
      itemBuilder: (BuildContext context, int index) {
        if (index == 0) return _NarrativeCard(state: s);
        final int i = index - 1;
        final TripSegment seg = s.segments[i];
        final String span = '${formatTime(_t(seg.startMs))}–${formatTime(_t(seg.endMs))}';
        switch (seg) {
          case TripLeg():
            final String mode = effectiveMode(seg, s.corrections);
            final bool corrected = mode != seg.mode;
            return ListTile(
              key: ValueKey<String>('diary_leg_$i'),
              leading: Icon(modeIcon(mode), color: modeColor(mode)),
              title: Text('${modeLabel(mode)} · ${formatDuration(seg.duration)}'),
              subtitle: Text(
                '${formatDistance(seg.distanceM)} · $span${corrected ? ' · đã sửa' : ''}',
              ),
              trailing: IconButton(
                key: ValueKey<String>('diary_edit_$i'),
                tooltip: 'Sửa phương tiện',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _pickMode(context, seg, mode),
              ),
              onTap: () => _focus(seg),
            );
          case TripStay():
            final NamedPlace? place = s.places[seg.startMs];
            return ListTile(
              key: ValueKey<String>('diary_stay_$i'),
              leading: const Icon(Icons.pause_circle_outline, color: Colors.deepPurple),
              title: Text(place?.name ?? 'Điểm dừng'),
              subtitle: Text(
                'Dừng ${formatDuration(seg.duration)} · $span'
                '${place != null && place.fromNote ? ' · ghi chú của bạn' : ''}',
              ),
              onTap: () => _focus(seg),
            );
          case TripGap():
            return ListTile(
              key: ValueKey<String>('diary_gap_$i'),
              leading: const Icon(Icons.signal_cellular_connected_no_internet_0_bar,
                  color: Colors.grey),
              title: Text('Mất tín hiệu GPS ${formatDuration(seg.duration)}'),
              subtitle: Text(span),
              onTap: () => _focus(seg),
            );
        }
      },
    );
  }
}

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.summary});

  final TripSummary summary;

  @override
  Widget build(BuildContext context) {
    final TextStyle? style = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: <Widget>[
          Text(formatDistance(summary.totalDistanceM), style: style),
          for (final MapEntry<String, double> e in summary.distanceByMode.entries)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(modeIcon(e.key), size: 16, color: modeColor(e.key)),
                const SizedBox(width: 4),
                Text(formatDistance(e.value), style: style),
              ],
            ),
          Text(
            '${summary.stayCount} điểm dừng · ${formatDuration(summary.stayTime)}',
            style: style,
          ),
        ],
      ),
    );
  }
}

class _StayDot extends StatelessWidget {
  const _StayDot();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.deepPurple,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: const Icon(Icons.pause, size: 14, color: Colors.white),
    );
  }
}
class _NarrativeCard extends StatelessWidget {
  const _NarrativeCard({required this.state});

  final TripDiaryState state;

  @override
  Widget build(BuildContext context) {
    final TripDiaryCubit cubit = context.read<TripDiaryCubit>();
    final TextTheme text = Theme.of(context).textTheme;
    final TripNarrative? n = state.narrative;

    Widget body;
    switch (state.narrativeStatus) {
      case NarrativeStatus.idle:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            FilledButton.tonalIcon(
              key: const ValueKey<String>('narrate_button'),
              onPressed: () => cubit.narrate(),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Viết tóm tắt chuyến đi'),
            ),
            const SizedBox(height: 4),
            Text(
              'Gửi giờ, thời lượng, phương tiện và tên điểm dừng tới máy chủ AI. '
              'Không gửi tọa độ.',
              style: text.bodySmall,
            ),
          ],
        );
      case NarrativeStatus.loading:
        body = const Row(
          children: <Widget>[
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 12),
            Text('Đang viết tóm tắt...'),
          ],
        );
      case NarrativeStatus.ready:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (n != null) ...<Widget>[
              Text(n.title, key: const ValueKey<String>('narrative_title'), style: text.titleMedium),
              const SizedBox(height: 4),
              Text(n.summary, key: const ValueKey<String>('narrative_summary')),
            ],
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    state.narrativeNote ??
                        (n?.source == NarrativeSource.ai
                            ? 'Viết bởi AI'
                            : 'Tóm tắt tự động, không dùng AI'),
                    style: text.bodySmall,
                  ),
                ),
                IconButton(
                  key: const ValueKey<String>('narrate_refresh'),
                  tooltip: 'Viết lại',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => cubit.narrate(force: true),
                ),
              ],
            ),
          ],
        );
    }
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(padding: const EdgeInsets.all(12), child: body),
    );
  }
}