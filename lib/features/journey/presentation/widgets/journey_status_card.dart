import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/journey_bloc.dart';
import '../bloc/journey_event.dart';
import '../bloc/journey_state.dart';
import '../journey_format.dart';
import 'gps_reliability_guide.dart';

export '../journey_format.dart' show formatDistance;

const List<(String, String, IconData)> _modes = <(String, String, IconData)>[
  ('walk', 'Đi bộ', Icons.directions_walk),
  ('motorbike', 'Xe máy', Icons.two_wheeler),
  ('car', 'Ô tô', Icons.directions_car),
  ('bus', 'Xe buýt', Icons.directions_bus),
  ('bike', 'Xe đạp', Icons.pedal_bike),
  ('stay', 'Đang dừng', Icons.pause_circle_outline),
];

class JourneyStatusCard extends StatelessWidget {
  const JourneyStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    // Lần đầu bắt đầu ghi hành trình thì hiện hướng dẫn để máy không ngắt định vị (chỉ một lần, chỉ Android).
    return BlocListener<JourneyBloc, JourneyState>(
      listenWhen: (JourneyState p, JourneyState c) =>
          p.status != JourneyStatus.recording && c.status == JourneyStatus.recording,
      listener: (BuildContext context, JourneyState _) => maybeShowGpsGuide(context),
      child: BlocBuilder<JourneyBloc, JourneyState>(
      buildWhen: (JourneyState p, JourneyState c) =>
          p.status != c.status ||
          p.pointCount != c.pointCount ||
          p.distanceM != c.distanceM ||
          p.modeLabel != c.modeLabel,
      builder: (BuildContext context, JourneyState s) {
        if (s.status != JourneyStatus.recording &&
            s.status != JourneyStatus.stopping) {
          return const SizedBox.shrink();
        }
        final bool recording = s.status == JourneyStatus.recording;
        return Card(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.fiber_manual_record, color: Colors.red, size: 14),
                    const SizedBox(width: 8),
                    Text(s.status == JourneyStatus.stopping ? 'Đang lưu...' : 'Đang ghi'),
                    const SizedBox(width: 12),
                    Text(formatDistance(s.distanceM),
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(width: 12),
                    Text('${s.pointCount} điểm',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: <Widget>[
                    for (final (String id, String label, IconData icon) in _modes)
                      ChoiceChip(
                        key: ValueKey<String>('mode_chip_$id'),
                        avatar: Icon(icon, size: 16),
                        label: Text(label),
                        visualDensity: VisualDensity.compact,
                        selected: s.modeLabel == id,
                        onSelected: recording
                            ? (_) => context
                                .read<JourneyBloc>()
                                .add(JourneyModeSelected(id))
                            : null,
                      ),
                  ],
                ),
                if (s.modeLabel == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Chọn phương tiện đang dùng để ghi nhãn dữ liệu.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
    );
  }
}