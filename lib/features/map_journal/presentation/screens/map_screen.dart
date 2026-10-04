import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/geo_position.dart';
import '../cubit/location_cubit.dart';
import '../cubit/location_state.dart';
import '../widgets/location_status_banner.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.tileProvider});
  final TileProvider? tileProvider;
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const LatLng _fallbackCenter = LatLng(10.7769, 106.7009);
  static const double _firstFixZoom = 16;

  final MapController _mapController = MapController();

  bool _mapReady = false;

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _centerOn(GeoPosition position, {required bool firstFix}) {
    if (!_mapReady) return;
    final double zoom = firstFix ? _firstFixZoom : _mapController.camera.zoom;
    _mapController.move(LatLng(position.latitude, position.longitude), zoom);
    if (firstFix) context.read<LocationCubit>().markCentered();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<LocationCubit, LocationState>(
      listenWhen: (LocationState prev, LocationState curr) =>
          curr.followUser &&
          curr.position != null &&
          (prev.position != curr.position || !prev.followUser),
      listener: (BuildContext context, LocationState state) {
        _centerOn(state.position!, firstFix: !state.hasCentered);
      },
      builder: (BuildContext context, LocationState state) {
        final GeoPosition? position = state.position;
        final LatLng? userLatLng = position == null
            ? null
            : LatLng(position.latitude, position.longitude);

        return Scaffold(
          body: Stack(
            children: <Widget>[
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: userLatLng ?? _fallbackCenter,
                  initialZoom: userLatLng == null ? 13 : _firstFixZoom,
                  minZoom: 3,
                  maxZoom: 19,
                  onMapReady: () {
                    _mapReady = true;
                    final LocationState current =
                        context.read<LocationCubit>().state;
                    if (current.position != null && !current.hasCentered) {
                      _centerOn(current.position!, firstFix: true);
                    }
                  },
                  onPositionChanged: (MapCamera camera, bool hasGesture) {
                    if (hasGesture) {
                      context
                          .read<LocationCubit>()
                          .setFollowUser(follow: false);
                    }
                  },
                ),
                children: <Widget>[
                  TileLayer(
                    urlTemplate:
                        'https://api.maptiler.com/maps/streets-v2/256/{z}/{x}/{y}.png?key={apiKey}',
                    additionalOptions: const <String, String>{'apiKey': String.fromEnvironment('MAPTILER_KEY')},
                    userAgentPackageName: 'vn.edu.hcmunre.smart_travel_journal',
                    maxNativeZoom: 19,
                    tileProvider: widget.tileProvider,
                    errorTileCallback: (tile, error, stackTrace) =>
                        debugPrint('Tile ${tile.coordinates} lỗi: $error'),
                  ),
                  if (position != null && userLatLng != null) ...<Widget>[
                    CircleLayer(
                      circles: <CircleMarker>[
                        CircleMarker(
                          point: userLatLng,
                          radius: position.accuracyMeters,
                          useRadiusInMeter: true,
                          color: const Color(0x222196F3),
                          borderColor: const Color(0x662196F3),
                          borderStrokeWidth: 1,
                        ),
                      ],
                    ),
                    MarkerLayer(
                      markers: <Marker>[
                        Marker(
                          point: userLatLng,
                          width: 22,
                          height: 22,
                          child: const _UserDot(),
                        ),
                      ],
                    ),
                  ],
                  const RichAttributionWidget(
                    attributions: <SourceAttribution>[
                      TextSourceAttribution('© OpenStreetMap contributors © CARTO'),
                    ],
                  ),
                ],
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: LocationStatusBanner(
                    state: state,
                    onRetry: () => context.read<LocationCubit>().locate(),
                    onOpenSettings: (failure) => context
                        .read<LocationCubit>()
                        .openSettingsFor(failure),
                  ),
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: 'Vị trí của tôi',
            onPressed: () => context.read<LocationCubit>().recenter(),
            child: Icon(
              state.followUser ? Icons.my_location : Icons.location_searching,
            ),
          ),
        );
      },
    );
  }
}

class _UserDot extends StatelessWidget {
  const _UserDot();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: Color(0xFF2196F3),
        shape: BoxShape.circle,
        border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 3)),
        boxShadow: <BoxShadow>[
          BoxShadow(color: Color(0x55000000), blurRadius: 4),
        ],
      ),
    );
  }
}