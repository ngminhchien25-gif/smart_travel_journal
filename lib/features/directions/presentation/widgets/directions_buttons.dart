import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../cubit/directions_cubit.dart';
import '../open_external_directions.dart';

class DirectionsButtons extends StatelessWidget {
  const DirectionsButtons({
    super.key,
    required this.destination,
    required this.name,
    this.onRouteRequested,
    this.onViewOnMap,
  });

  final LatLng destination;
  final String name;

  final VoidCallback? onRouteRequested;

  final VoidCallback? onViewOnMap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        TextButton.icon(
          onPressed: () {
            context.read<DirectionsCubit>().routeTo(destination, name: name);
            onRouteRequested?.call();
          },
          icon: const Icon(Icons.directions),
          label: const Text('Chỉ đường'),
        ),
        if (onViewOnMap != null)
          TextButton.icon(
            onPressed: onViewOnMap,
            icon: const Icon(Icons.map_outlined),
            label: const Text('Xem trên bản đồ'),
          )
        else
          TextButton.icon(
            onPressed: () => openExternalDirections(
              context,
              destination,
              context.read<DirectionsCubit>().state.mode,
            ),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Google Maps'),
          ),
      ],
    );
  }
}