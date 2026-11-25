import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/geo/geo_utils.dart';
import '../../../../core/map/app_tile_layer.dart';
import '../../../directions/domain/entities/route_info.dart';
import '../../../directions/presentation/cubit/directions_cubit.dart';
import '../../../directions/presentation/cubit/directions_state.dart';
import '../../../directions/presentation/widgets/route_layers.dart';
import '../../../directions/presentation/widgets/route_summary_card.dart';
import '../../../journey/presentation/bloc/journey_bloc.dart';
import '../../../journey/presentation/bloc/journey_event.dart';
import '../../../journey/presentation/bloc/journey_state.dart';
import '../../../journey/presentation/journey_format.dart';
import '../../../journey/presentation/screens/journey_list_screen.dart';
import '../../../journey/presentation/widgets/journey_polyline_layer.dart';
import '../../../journey/presentation/widgets/journey_status_card.dart';
import '../../../notes/domain/entities/note.dart';
import '../../../notes/domain/entities/note_category.dart';
import '../../../notes/presentation/cubit/notes_cubit.dart';
import '../../../notes/presentation/cubit/notes_state.dart';
import '../../../notes/presentation/widgets/category_filter_bar.dart';
import '../../../notes/presentation/widgets/note_cluster_layer.dart';
import '../../../notes/presentation/widgets/note_detail_sheet.dart';
import '../../../notes/presentation/widgets/note_form_sheet.dart';
import '../../../places/domain/entities/ai_suggestion.dart';
import '../../../places/domain/entities/place.dart';
import '../../../places/domain/repositories/place_repository.dart';
import '../../../places/presentation/widgets/ai_suggestion_sheet.dart';
import '../../../places/presentation/widgets/place_detail_sheet.dart';
import '../../../places/presentation/widgets/place_search_view.dart';
import '../../../places/presentation/place_tracking.dart';
import '../../../sync/presentation/widgets/sync_status_bar.dart';
import '../../domain/entities/geo_position.dart';
import '../../domain/radius_filter.dart';
import '../cubit/location_cubit.dart';
import '../cubit/location_state.dart';
import '../cubit/radius_filter_cubit.dart';
import '../cubit/radius_places_cubit.dart';
import '../widgets/location_status_banner.dart';
import '../widgets/radius_filter_bar.dart';
import '../widgets/radius_place_layer.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.tileProvider, this.placeRepository});

  final TileProvider? tileProvider;

  final PlaceRepository? placeRepository;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const LatLng _fallbackCenter = LatLng(10.7769, 106.7009);
  static const double _firstFixZoom = 16;
  static const double _focusZoom = 17;

  static const double _reloadDistanceM = 100;

  final MapController _mapController = MapController();

  final RadiusFilterCubit _radius = RadiusFilterCubit();
  late final RadiusPlacesCubit _places = RadiusPlacesCubit(
    repository: () => widget.placeRepository ?? sl<PlaceRepository>(),
  );
  StreamSubscription<RadiusFilterState>? _radiusSub;

  bool _mapReady = false;
  LatLng? _highlighted;

  LatLng? _center;
  LatLng? _placesCenter;

  @override
  void initState() {
    super.initState();
    _radiusSub = _radius.stream.listen((_) => _syncPlaces());
  }

  @override
  void dispose() {
    _radiusSub?.cancel();
    _radius.close();
    _places.close();
    _mapController.dispose();
    super.dispose();
  }

  void _syncPlaces() {
    final RadiusFilterState r = _radius.state;
    final LatLng? c = _center;
    if (!r.enabled || !r.showPlaces || c == null) {
      _placesCenter = null;
      _places.clear();
      return;
    }
    // Đổi bán kính không tải lại: thanh trượt chỉ lọc trên dữ liệu đã có.
    final LatLng? loaded = _placesCenter;
    if (loaded != null && haversineM(loaded, c) <= _reloadDistanceM) return;
    _placesCenter = c;
    _places.load(c);
  }

  void _retryPlaces() {
    _placesCenter = null;
    _syncPlaces();
  }

  void _centerOn(GeoPosition position, {required bool firstFix}) {
    if (!_mapReady) return;
    final double zoom = firstFix ? _firstFixZoom : _mapController.camera.zoom;
    _mapController.move(LatLng(position.latitude, position.longitude), zoom);
    if (firstFix) context.read<LocationCubit>().markCentered();
  }

  void _showPlace(AiSuggestion s) {
    final LatLng p = s.place.position;
    setState(() => _highlighted = p);
    context.read<LocationCubit>().setFollowUser(follow: false);
    _focusAbove(p);
    showPlaceDetailSheet(context, s).whenComplete(() {
      if (mounted) setState(() => _highlighted = null);
    });
  }

  void _openPlace(PlaceDistance pd) => _showPlace(
    AiSuggestion(
      place: pd.place,
      distanceM: pd.distanceM,
      score: 0,
      reason: 'Địa điểm trong bán kính bạn đã chọn.',
      generatedAt: DateTime.now().toUtc(),
    ),
  );

  void _focusAbove(LatLng p) {
    if (!_mapReady) return;
    const double zoom = _focusZoom;
    final double height = MediaQuery.of(context).size.height;
    final double metersPerPx =
        156543.03392 * math.cos(p.latitudeInRad) / math.pow(2, zoom);
    final double dLat = (height * 0.22 * metersPerPx) / 111320;
    _mapController.move(LatLng(p.latitude - dLat, p.longitude), zoom);
  }

  String? _activeJourneyId(BuildContext context) =>
      context.read<JourneyBloc>().state.journey?.id;

  List<Note> _notesToShow(
    NotesState notes,
    RadiusFilterState radius,
    LatLng? center,
  ) {
    if (!radius.enabled) return notes.visibleNotes.toList();
    if (!radius.showNotes) return const <Note>[];
    if (center == null) return notes.visibleNotes.toList();
    return filterByRadius<Note>(
      notes.visibleNotes,
      (Note n) => n.position,
      center,
      radius.radiusM,
    );
  }

  bool _categoryAllowed(NotesState notes, Place place) {
    final Object? f = notes.categoryFilter;
    if (f == null) return true;
    if (f is NoteCategory) return f == place.category;
    if (f is Iterable) return f.isEmpty || f.contains(place.category);
    return true;
  }

  List<PlaceDistance> _placesToShow(
    RadiusFilterState radius,
    RadiusPlacesState placesState,
    NotesState notes,
    LatLng? center,
  ) {
    if (!radius.enabled || !radius.showPlaces || center == null) {
      return const <PlaceDistance>[];
    }
    return selectPlacesToShow(
      places: placesState.places,
      center: center,
      radiusM: radius.radiusM,
      notePositions: <LatLng>[
        for (final Note n in notes.notes)
          if (!n.isDeleted) n.position,
      ],
      categoryAllowed: (Place p) => _categoryAllowed(notes, p),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<JourneyBloc, JourneyState>(
      listenWhen: (JourneyState p, JourneyState c) =>
          (c.errorMessage != null && c.errorMessage != p.errorMessage) ||
          (c.lastFinished != null && c.lastFinished != p.lastFinished),
      listener: (BuildContext context, JourneyState s) {
        final String? text =
            s.errorMessage ??
            (s.lastFinished == null
                ? null
                : 'Đã lưu hành trình · ${formatDistance(s.lastFinished!.distanceM)}');
        if (text != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(text)));
        }
      },
      child: BlocListener<LocationCubit, LocationState>(
        listenWhen: (LocationState p, LocationState c) =>
            p.position != c.position,
        listener: (BuildContext context, LocationState s) {
          final GeoPosition? pos = s.position;
          if (pos == null) return;
          _center = LatLng(pos.latitude, pos.longitude);
          prefetchNearbyPlacePhotos(_center!);
          _syncPlaces();
        },
        child: BlocConsumer<LocationCubit, LocationState>(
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
            _center = userLatLng;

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
                      onLongPress: (TapPosition _, LatLng point) =>
                          showNoteFormSheet(
                            context,
                            point,
                            journeyId: _activeJourneyId(context),
                          ),
                      onMapReady: () {
                        _mapReady = true;
                        final LocationState current = context
                            .read<LocationCubit>()
                            .state;
                        if (current.position != null && !current.hasCentered) {
                          _centerOn(current.position!, firstFix: true);
                        }
                      },
                      onPositionChanged: (MapCamera camera, bool hasGesture) {
                        if (hasGesture) {
                          context.read<LocationCubit>().setFollowUser(
                            follow: false,
                          );
                        }
                      },
                    ),
                    children: <Widget>[
                      buildAppTileLayer(tileProvider: widget.tileProvider),

                      const JourneyPolylineLayer(),

                      const RoutePolylineLayer(),
                      const RouteDestinationLayer(),

                      BlocBuilder<RadiusFilterCubit, RadiusFilterState>(
                        bloc: _radius,
                        builder:
                            (BuildContext context, RadiusFilterState radius) {
                              if (!radius.enabled || userLatLng == null) {
                                return const SizedBox.shrink();
                              }
                              return CircleLayer(
                                circles: <CircleMarker>[
                                  CircleMarker(
                                    point: userLatLng,
                                    radius: radius.radiusM,
                                    useRadiusInMeter: true,
                                    color: const Color(0x144CAF50),
                                    borderColor: const Color(0xAA4CAF50),
                                    borderStrokeWidth: 2,
                                  ),
                                ],
                              );
                            },
                      ),

                      if (_highlighted != null)
                        MarkerLayer(
                          markers: <Marker>[
                            Marker(
                              point: _highlighted!,
                              width: 44,
                              height: 44,
                              alignment: Alignment.topCenter,
                              child: const Icon(
                                Icons.place,
                                color: Colors.deepOrange,
                                size: 44,
                              ),
                            ),
                          ],
                        ),

                      BlocBuilder<RadiusFilterCubit, RadiusFilterState>(
                        bloc: _radius,
                        builder:
                            (BuildContext context, RadiusFilterState radius) =>
                                BlocBuilder<
                                  RadiusPlacesCubit,
                                  RadiusPlacesState
                                >(
                                  bloc: _places,
                                  builder:
                                      (
                                        BuildContext context,
                                        RadiusPlacesState ps,
                                      ) => BlocBuilder<NotesCubit, NotesState>(
                                        buildWhen:
                                            (NotesState p, NotesState c) =>
                                                p.notes != c.notes ||
                                                p.categoryFilter !=
                                                    c.categoryFilter,
                                        builder:
                                            (
                                              BuildContext context,
                                              NotesState notes,
                                            ) => RadiusPlaceLayer(
                                              places: _placesToShow(
                                                radius,
                                                ps,
                                                notes,
                                                userLatLng,
                                              ).take(kMaxPlaceMarkers).toList(),
                                              onTap: _openPlace,
                                            ),
                                      ),
                                ),
                      ),

                      BlocBuilder<NotesCubit, NotesState>(
                        buildWhen: (NotesState p, NotesState c) =>
                            p.notes != c.notes ||
                            p.categoryFilter != c.categoryFilter,
                        builder: (BuildContext context, NotesState notes) =>
                            BlocBuilder<RadiusFilterCubit, RadiusFilterState>(
                              bloc: _radius,
                              builder:
                                  (
                                    BuildContext context,
                                    RadiusFilterState radius,
                                  ) => NoteClusterLayer(
                                    notes: _notesToShow(
                                      notes,
                                      radius,
                                      userLatLng,
                                    ),
                                    onTap: (note) =>
                                        showNoteDetailSheet(context, note),
                                  ),
                            ),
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

                      buildAppAttribution(),
                    ],
                  ),

                  BlocListener<DirectionsCubit, DirectionsState>(
                    listenWhen: (DirectionsState p, DirectionsState c) =>
                        c.status == DirectionsStatus.success &&
                        p.route != c.route,
                    listener: (BuildContext context, DirectionsState s) {
                      final RouteInfo? route = s.route;
                      if (route == null || !_mapReady) return;
                      context.read<LocationCubit>().setFollowUser(
                        follow: false,
                      );
                      _mapController.fitCamera(
                        CameraFit.coordinates(
                          coordinates: route.points,
                          padding: const EdgeInsets.fromLTRB(40, 220, 40, 120),
                        ),
                      );
                    },
                    child: const SizedBox.shrink(),
                  ),

                  SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        LocationStatusBanner(
                          state: state,
                          onRetry: () => context.read<LocationCubit>().locate(),
                          onOpenSettings: (failure) => context
                              .read<LocationCubit>()
                              .openSettingsFor(failure),
                        ),
                        const CategoryFilterBar(),
                        BlocBuilder<RadiusFilterCubit, RadiusFilterState>(
                          bloc: _radius,
                          builder:
                              (
                                BuildContext context,
                                RadiusFilterState radius,
                              ) =>
                                  BlocBuilder<
                                    RadiusPlacesCubit,
                                    RadiusPlacesState
                                  >(
                                    bloc: _places,
                                    builder:
                                        (
                                          BuildContext context,
                                          RadiusPlacesState ps,
                                        ) =>
                                            BlocBuilder<NotesCubit, NotesState>(
                                              buildWhen:
                                                  (
                                                    NotesState p,
                                                    NotesState c,
                                                  ) =>
                                                      p.notes != c.notes ||
                                                      p.categoryFilter !=
                                                          c.categoryFilter,
                                              builder:
                                                  (
                                                    BuildContext context,
                                                    NotesState notes,
                                                  ) {
                                                    final bool active =
                                                        radius.enabled &&
                                                        userLatLng != null;
                                                    return RadiusFilterBar(
                                                      state: radius,
                                                      hasPosition:
                                                          userLatLng != null,
                                                      noteCount:
                                                          active &&
                                                              radius.showNotes
                                                          ? _notesToShow(
                                                              notes,
                                                              radius,
                                                              userLatLng,
                                                            ).length
                                                          : null,
                                                      placeCount:
                                                          active &&
                                                              radius.showPlaces
                                                          ? _placesToShow(
                                                              radius,
                                                              ps,
                                                              notes,
                                                              userLatLng,
                                                            ).length
                                                          : null,
                                                      placesLoading:
                                                          ps.status ==
                                                          RadiusPlacesStatus
                                                              .loading,
                                                      placesError:
                                                          ps.errorMessage,
                                                      onToggle: _radius.toggle,
                                                      onRadiusChanged:
                                                          _radius.setRadius,
                                                      onToggleNotes:
                                                          _radius.toggleNotes,
                                                      onTogglePlaces:
                                                          _radius.togglePlaces,
                                                      onRetryPlaces:
                                                          _retryPlaces,
                                                    );
                                                  },
                                            ),
                                  ),
                        ),
                        const JourneyStatusCard(),
                        const SyncStatusBar(),
                        const RouteSummaryCard(),
                      ],
                    ),
                  ),
                ],
              ),
              floatingActionButton: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FloatingActionButton.small(
                    heroTag: 'journey_history',
                    tooltip: 'Lịch sử hành trình',
                    onPressed: () => openJourneyList(context),
                    child: const Icon(Icons.history),
                  ),
                  const SizedBox(height: 12),
                  BlocBuilder<JourneyBloc, JourneyState>(
                    buildWhen: (JourneyState p, JourneyState c) =>
                        p.status != c.status,
                    builder: (BuildContext context, JourneyState js) {
                      final bool recording =
                          js.status == JourneyStatus.recording;
                      final bool busy =
                          js.status == JourneyStatus.starting ||
                          js.status == JourneyStatus.stopping;
                      return FloatingActionButton.small(
                        heroTag: 'journey_toggle',
                        tooltip: recording
                            ? 'Kết thúc hành trình'
                            : 'Bắt đầu hành trình',
                        backgroundColor: recording ? Colors.red : null,
                        foregroundColor: recording ? Colors.white : null,
                        onPressed: busy
                            ? null
                            : () => context.read<JourneyBloc>().add(
                                recording
                                    ? const JourneyStopRequested()
                                    : const JourneyStartRequested(),
                              ),
                        child: Icon(
                          recording ? Icons.stop : Icons.directions_walk,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  if (userLatLng != null) ...<Widget>[
                    FloatingActionButton.small(
                      heroTag: 'search_places',
                      tooltip: 'Tìm địa điểm',
                      onPressed: () => showPlaceSearchSheet(
                        context,
                        origin: userLatLng,
                        onSelectPlace: _showPlace,
                      ),
                      child: const Icon(Icons.search),
                    ),
                    const SizedBox(height: 12),
                    FloatingActionButton.small(
                      heroTag: 'recommend',
                      tooltip: 'Gợi ý quanh đây',
                      onPressed: () => showAiSuggestionSheet(
                        context,
                        origin: userLatLng,
                        onSelectPlace: _showPlace,
                      ),
                      child: const Icon(Icons.explore),
                    ),
                    const SizedBox(height: 12),
                    FloatingActionButton.small(
                      heroTag: 'add_note_here',
                      tooltip: 'Ghi chú tại đây',
                      onPressed: () => showNoteFormSheet(
                        context,
                        userLatLng,
                        journeyId: _activeJourneyId(context),
                      ),
                      child: const Icon(Icons.edit_location_alt),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FloatingActionButton(
                    heroTag: 'recenter',
                    tooltip: 'Vị trí của tôi',
                    onPressed: () => context.read<LocationCubit>().recenter(),
                    child: Icon(
                      state.followUser
                          ? Icons.my_location
                          : Icons.location_searching,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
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
        border: Border.fromBorderSide(
          BorderSide(color: Colors.white, width: 3),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(color: Color(0x55000000), blurRadius: 4),
        ],
      ),
    );
  }
}
