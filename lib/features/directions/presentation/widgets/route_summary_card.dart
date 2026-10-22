import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../journey/presentation/journey_format.dart';
import '../../domain/entities/route_info.dart';
import '../cubit/directions_cubit.dart';
import '../cubit/directions_state.dart';
import '../directions_format.dart';
import '../open_external_directions.dart';

class RouteSummaryCard extends StatelessWidget {
  const RouteSummaryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DirectionsCubit, DirectionsState>(
      builder: (BuildContext context, DirectionsState s) {
        final dest = s.destination;
        if (s.status == DirectionsStatus.idle || dest == null) {
          return const SizedBox.shrink();
        }
        final DirectionsCubit cubit = context.read<DirectionsCubit>();
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Đến ${s.destinationName ?? 'địa điểm'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      IconButton(
                        key: const ValueKey<String>('route_close'),
                        tooltip: 'Tắt chỉ đường',
                        icon: const Icon(Icons.close),
                        onPressed: cubit.clear,
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      for (final TravelMode m in TravelMode.values)
                        ChoiceChip(
                          key: ValueKey<String>('route_mode_${m.name}'),
                          avatar: Icon(travelModeIcon(m), size: 18),
                          label: Text(travelModeLabel(m)),
                          selected: s.mode == m,
                          onSelected: (_) => cubit.setMode(m),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _body(context, s, cubit),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, DirectionsState s, DirectionsCubit cubit) {
    switch (s.status) {
      case DirectionsStatus.idle:
        return const SizedBox.shrink();
      case DirectionsStatus.loading:
        return const Row(
          children: <Widget>[
            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 8),
            Text('Đang tìm đường...'),
          ],
        );
      case DirectionsStatus.failure:
        return Row(
          children: <Widget>[
            Expanded(
              child: Text(
                s.errorMessage ?? 'Không tìm được đường đi',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            TextButton(
              key: const ValueKey<String>('route_retry'),
              onPressed: () => cubit.routeTo(s.destination!, name: s.destinationName ?? ''),
              child: const Text('Thử lại'),
            ),
          ],
        );
      case DirectionsStatus.success:
        final RouteInfo r = s.route!;
        return Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '${formatDistance(r.distanceM)} · ${formatTravelDuration(r.durationS)}',
                key: const ValueKey<String>('route_summary'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              key: const ValueKey<String>('route_external'),
              onPressed: () => openExternalDirections(context, s.destination!, s.mode),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Google Maps'),
            ),
          ],
        );
    }
  }
}