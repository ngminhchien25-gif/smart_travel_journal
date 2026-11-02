import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../notes/presentation/note_category_style.dart';
import '../../../places/domain/entities/place.dart';

class RadiusPlaceLayer extends StatelessWidget {
  const RadiusPlaceLayer({
    super.key,
    required this.places,
    required this.onTap,
  });

  final List<PlaceDistance> places;
  final void Function(PlaceDistance place) onTap;

  @override
  Widget build(BuildContext context) {
    return MarkerLayer(
      markers: <Marker>[
        for (final PlaceDistance pd in places)
          Marker(
            point: pd.place.position,
            width: 30,
            height: 30,
            child: GestureDetector(
              key: ValueKey<String>('place_marker_${pd.place.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(pd),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: pd.place.category.color, width: 2),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(color: Color(0x44000000), blurRadius: 3),
                  ],
                ),
                child: Icon(
                  pd.place.category.icon,
                  size: 16,
                  color: pd.place.category.color,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
