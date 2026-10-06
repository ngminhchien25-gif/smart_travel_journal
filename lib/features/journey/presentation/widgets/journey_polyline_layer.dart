import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';

import '../bloc/journey_bloc.dart';
import '../bloc/journey_state.dart';

class JourneyPolylineLayer extends StatelessWidget {
  const JourneyPolylineLayer({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<JourneyBloc, JourneyState>(
      buildWhen: (JourneyState p, JourneyState c) =>
          p.pointCount != c.pointCount || p.status != c.status,
      builder: (BuildContext context, JourneyState s) => PolylineLayer(
        polylines: <Polyline>[
          if (s.path.length >= 2)
            Polyline(
              points: s.path,
              strokeWidth: 5,
              color: const Color(0xFF1E88E5),
            ),
        ],
      ),
    );
  }
}