import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

TileLayer buildAppTileLayer({TileProvider? tileProvider}) {
  return TileLayer(
    urlTemplate:
        'https://api.maptiler.com/maps/streets-v2/256/{z}/{x}/{y}.png?key={apiKey}',
    additionalOptions: const <String, String>{
      'apiKey': String.fromEnvironment('MAPTILER_KEY'),
    },
    userAgentPackageName: 'vn.edu.hcmunre.smart_travel_journal',
    maxNativeZoom: 19,
    tileProvider: tileProvider,
    errorTileCallback: (tile, error, stackTrace) =>
        debugPrint('Tile ${tile.coordinates} lỗi: $error'),
  );
}

Widget buildAppAttribution() => const RichAttributionWidget(
      attributions: <SourceAttribution>[
        TextSourceAttribution('© MapTiler © OpenStreetMap contributors'),
      ],
    );