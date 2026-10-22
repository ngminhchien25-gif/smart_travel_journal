import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/route_info.dart';
import '../cubit/directions_cubit.dart';
import '../cubit/directions_state.dart';

class RoutePolylineLayer extends StatelessWidget {
  const RoutePolylineLayer({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DirectionsCubit, DirectionsState>(
      buildWhen: (DirectionsState p, DirectionsState c) => p.route != c.route,
      builder: (BuildContext context, DirectionsState s) {
        final RouteInfo? route = s.route;
        if (route == null || s.status == DirectionsStatus.idle) {
          return const SizedBox.shrink();
        }
        return PolylineLayer(
          polylines: <Polyline>[
            Polyline(
              points: route.points,
              strokeWidth: 5,
              color: Theme.of(context).colorScheme.primary,
              borderStrokeWidth: 2,
              borderColor: Colors.white,
            ),
          ],
        );
      },
    );
  }
}

class RouteDestinationLayer extends StatelessWidget {
  const RouteDestinationLayer({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DirectionsCubit, DirectionsState>(
      buildWhen: (DirectionsState p, DirectionsState c) =>
          p.destination != c.destination || p.status != c.status,
      builder: (BuildContext context, DirectionsState s) {
        final LatLng? dest = s.destination;
        if (dest == null || s.status == DirectionsStatus.idle) {
          return const SizedBox.shrink();
        }
        return MarkerLayer(
          markers: <Marker>[
            Marker(
              point: dest,
              width: 44,
              height: 44,
              alignment: Alignment.topCenter,
              child: const Icon(Icons.location_on, color: Colors.red, size: 44),
            ),
          ],
        );
      },
    );
  }
}