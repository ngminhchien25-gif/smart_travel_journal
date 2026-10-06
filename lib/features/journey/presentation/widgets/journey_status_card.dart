import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/journey_bloc.dart';
import '../bloc/journey_state.dart';

String formatDistance(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(2).replaceAll('.', ',')} km';

class JourneyStatusCard extends StatelessWidget {
  const JourneyStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<JourneyBloc, JourneyState>(
      buildWhen: (JourneyState p, JourneyState c) =>
          p.status != c.status ||
          p.pointCount != c.pointCount ||
          p.distanceM != c.distanceM,
      builder: (BuildContext context, JourneyState s) {
        if (s.status != JourneyStatus.recording &&
            s.status != JourneyStatus.stopping) {
          return const SizedBox.shrink();
        }
        return Card(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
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
          ),
        );
      },
    );
  }
}